import { create } from 'zustand';
import type { AgentEvent, Progress, Style } from './command';

// The Mac's ActivityCenter: builds from `visor progress`/visor.cmd run, coding agents' sessions,
// and `visor notify` banners. Each island keeps its own copy; every island hears every command.

export type ActivityState = 'running' | 'waiting' | 'done' | 'failed';

export interface Activity {
  id: string;
  kind: 'progress' | 'agent';
  title: string;
  message: string | null;
  /** "claude", "codex" or "generic" for an agent. */
  source: string | null;
  state: ActivityState;
  /** The ring's fill while running, or null for busy. */
  fraction: number | null;
  startedAt: number;
  updatedAt: number;
}

export interface Banner {
  title: string;
  subtitle: string | null;
  style: Style;
  /** An agent waiting on you, tinted apart from a plain message. */
  attention: boolean;
  shownAt: number;
}

const HOUR = 60 * 60_000;
const RECENT = 20;
export const BANNER_MS = 4000;
/** The same banner sent again within this long is dropped. */
const BANNER_REPEAT = 2000;

export const isFinished = (a: Activity) => a.state === 'done' || a.state === 'failed';

/** When it leaves the island on its own: a result lingers to be noticed, a silent run is dropped after a while. */
export function expiresAt(a: Activity) {
  if (isFinished(a)) return a.updatedAt + 8000;
  return a.updatedAt + (a.kind === 'agent' || a.state === 'waiting' ? 2 * HOUR : 10 * 60_000);
}

const RANK: Record<ActivityState, number> = { waiting: 0, done: 1, failed: 1, running: 2 };

/** The one the closed island shows: something waiting on you, then a fresh result, then what's running; newest first. */
export const topActivity = (live: Activity[]) => [...live].sort((a, b) => RANK[a.state] - RANK[b.state] || b.updatedAt - a.updatedAt)[0] ?? null;

export const agentName = (a: Activity) => (a.source === 'claude' ? 'Claude' : a.source === 'codex' ? 'Codex' : a.title);

export function took(ms: number) {
  const s = Math.round(ms / 1000);
  return s < 60 ? `${s}s` : `${Math.floor(s / 60)}m ${s % 60}s`;
}

type Update = Pick<Activity, 'id' | 'kind' | 'state' | 'fraction'> & Partial<Pick<Activity, 'title' | 'message' | 'source'>>;

/** Adds the activity or updates the one with its id; a missing field keeps what was there. */
export function upsert(live: Activity[], recent: Activity[], u: Update, now: number) {
  const was = live.find((a) => a.id === u.id);
  let next: Activity;
  // A finished build that reports again is a new run.
  if (was && !(isFinished(was) && !isFinished({ ...was, state: u.state }))) {
    const finishing = !isFinished(was) && isFinished({ ...was, state: u.state });
    next = {
      ...was,
      title: u.title || was.title,
      source: u.source ?? was.source,
      // A run that finishes says how long it took, as the Mac's `visor run` does.
      message: u.message ?? (u.state === was.state ? was.message : finishing && u.kind === 'progress' ? took(now - was.startedAt) : null),
      state: u.state,
      fraction: u.fraction,
      updatedAt: now,
    };
  } else {
    const fallback = u.kind === 'agent' ? (u.source && u.source !== 'generic' ? u.source.charAt(0).toUpperCase() + u.source.slice(1) : 'Agent') : 'Working';
    next = { id: u.id, kind: u.kind, title: u.title || was?.title || fallback, message: u.message ?? null, source: u.source ?? null, state: u.state, fraction: u.fraction, startedAt: now, updatedAt: now };
  }
  return {
    live: was ? live.map((a) => (a.id === u.id ? next : a)) : [...live, next],
    recent: [next, ...recent.filter((a) => !(a.id === next.id && a.startedAt === next.startedAt))].slice(0, RECENT),
  };
}

let expiry: ReturnType<typeof setTimeout> | undefined;
let bannerOff: ReturnType<typeof setTimeout> | undefined;

interface Activities {
  live: Activity[];
  recent: Activity[];
  banner: Banner | null;
  progress: (id: string, progress: Progress, title: string | null) => void;
  /** True when the agent just started waiting on you, for the caller to chime. */
  agent: (id: string, source: string, event: AgentEvent, project: string | null, message: string | null) => boolean;
  notify: (b: Omit<Banner, 'shownAt'>) => boolean;
  dismiss: (id: string) => void;
}

export const useActivity = create<Activities>()((set, get) => {
  /** No ticking: one timeout runs until the earliest activity expires. */
  const schedule = () => {
    clearTimeout(expiry);
    const next = Math.min(...get().live.map(expiresAt));
    if (!Number.isFinite(next)) return;
    expiry = setTimeout(
      () => {
        set((s) => ({ live: s.live.filter((a) => expiresAt(a) > Date.now()) }));
        schedule();
      },
      Math.max(0, next - Date.now()),
    );
  };
  const apply = (u: Update) => {
    set((s) => upsert(s.live, s.recent, u, Date.now()));
    schedule();
  };
  const show = (banner: Banner) => {
    clearTimeout(bannerOff);
    set({ banner });
    bannerOff = setTimeout(() => set({ banner: null }), BANNER_MS);
  };
  return {
    live: [],
    recent: [],
    banner: null,
    progress: (id, progress, title) =>
      apply({
        id: `progress:${id}`,
        kind: 'progress',
        title: title ?? undefined,
        state: typeof progress === 'number' || progress === 'busy' ? 'running' : progress,
        fraction: typeof progress === 'number' ? progress : null,
      }),
    agent: (id, source, event, project, message) => {
      const key = `agent:${id}`;
      if (event === 'end') {
        set((s) => ({ live: s.live.filter((a) => a.id !== key) }));
        schedule();
        return false;
      }
      const wasWaiting = get().live.find((a) => a.id === key)?.state === 'waiting';
      apply({ id: key, kind: 'agent', title: project ?? undefined, message: message ?? undefined, source, state: event === 'working' ? 'running' : event, fraction: null });
      const now = get().live.find((a) => a.id === key);
      if (event !== 'waiting' || wasWaiting || !now) return false;
      show({ title: `${agentName(now)} needs you`, subtitle: now.title, style: 'info', attention: true, shownAt: Date.now() });
      return true;
    },
    notify: (b) => {
      const was = get().banner;
      if (was && was.title === b.title && Date.now() - was.shownAt < BANNER_REPEAT) return false;
      show({ ...b, shownAt: Date.now() });
      return true;
    },
    dismiss: (id) => {
      set((s) => ({ live: s.live.filter((a) => a.id !== id) }));
      schedule();
    },
  };
});
