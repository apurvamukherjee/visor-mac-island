import { create } from 'zustand';
import { persist } from 'zustand/middleware';
import { listen } from '@tauri-apps/api/event';
import { getCurrentWindow } from '@tauri-apps/api/window';
import { getCurrentWebviewWindow } from '@tauri-apps/api/webviewWindow';
import { useSystem } from '../native';
import { connectedDevice, type DeviceKind } from './devices';
import { useSettings } from '../settings/store';
import { ringBell } from '../../../website/src/notch/bell';
import { isDue } from '../tasks/queue';
import { useTasks } from '../tasks/store';

export type Tab = 'home' | 'shelf' | 'dev';

/** What the closed island briefly grows to show, one at a time, newest wins. */
export type Transient =
  | { kind: 'hud'; hud: 'volume' | 'brightness'; value: number; muted: boolean }
  | { kind: 'battery'; plugged: boolean; level: number }
  | { kind: 'peek' }
  | { kind: 'unlock' }
  | { kind: 'screenshot' }
  | { kind: 'device'; device: DeviceKind; name: string }
  | { kind: 'error'; text: string };

interface Island {
  open: boolean;
  tab: Tab;
  transient: Transient | null;
  /** Epoch ms when the running timer rings, or null. */
  timerEnd: number | null;
  /** Epoch ms the running timer was started, for its progress. */
  timerStart: number | null;
  ringing: boolean;
  mirror: boolean;
  /** How many times Next was pressed on the tasks panel since the island opened. */
  taskIndex: number;
  setOpen: (open: boolean) => void;
  setTab: (tab: Tab) => void;
  flash: (t: Transient, ms?: number) => void;
  startTimer: (minutes: number) => void;
  addMinute: () => void;
  stopTimer: () => void;
  toggleMirror: () => void;
  nextTask: () => void;
}

// TimerManager.presetMinutes and its four-second ring.
export const TIMER_PRESETS = [1, 5, 10, 15, 25, 60];
const RING_MS = 4000;
const FLASH_MS = 1800;
const PEEK_MS = 2500;
const DEVICE_MS = 5000;
const ERROR_MS = 4000;
// The levels a laptop on battery gets a word about, as macOS warns at 20% and 10%.
const LOW_BATTERY = [0.2, 0.1];

let clearTransient: ReturnType<typeof setTimeout> | undefined;
let ring: ReturnType<typeof setTimeout> | undefined;
let quiet: ReturnType<typeof setTimeout> | undefined;

/** The timer lives in localStorage, so every monitor's island shows it and a rebuilt island picks it back up. */
export const useIsland = create<Island>()(
  persist(
    (set, get) => ({
      open: false,
      tab: 'home',
      transient: null,
      timerEnd: null,
      timerStart: null,
      ringing: false,
      mirror: false,
      taskIndex: 0,
      // Reset on the way in, not out, so the task card doesn't change under the closing fade.
      setOpen: (open) => set(open ? { open, taskIndex: 0 } : { open }),
      setTab: (tab) => set({ tab, open: true }),
      flash: (transient, ms = FLASH_MS) => {
        clearTimeout(clearTransient);
        set({ transient });
        clearTransient = setTimeout(() => set({ transient: null }), ms);
      },
      startTimer: (minutes) => set({ timerStart: Date.now(), timerEnd: Date.now() + minutes * 60_000, ringing: false }),
      stopTimer: () => set({ timerEnd: null, timerStart: null, ringing: false }),
      addMinute: () => set((s) => ({ timerEnd: s.timerEnd === null ? null : s.timerEnd + 60_000 })),
      toggleMirror: () => set({ mirror: !get().mirror }),
      nextTask: () => set((s) => ({ taskIndex: s.taskIndex + 1 })),
    }),
    { name: 'visor-timer', partialize: (s) => ({ timerEnd: s.timerEnd, timerStart: s.timerStart }) },
  ),
);

/**
 * One timeout to ring and one to go quiet, no ticking: the views redraw from timerEnd on their own clock.
 * timerEnd stays set through the ring, so an island that hears about it late still rings with the rest.
 */
function scheduleRing(end: number | null) {
  clearTimeout(ring);
  clearTimeout(quiet);
  if (end === null) {
    if (useIsland.getState().ringing) useIsland.setState({ ringing: false });
    return;
  }
  const left = end - Date.now();
  // A timer that ran out while Visor was closed is stale, not something to ring for now.
  if (left < -RING_MS) return useIsland.setState({ timerEnd: null, timerStart: null });
  ring = setTimeout(() => {
    // Every island shows the bell, but only the first monitor's plays it, or several screens ring in chorus.
    if (getCurrentWindow().label.endsWith('-0')) ringBell();
    useIsland.setState({ ringing: true });
  }, left);
  quiet = setTimeout(() => useIsland.setState({ timerEnd: null, timerStart: null, ringing: false }), left + RING_MS);
}

const MAX_WAIT = 24 * 60 * 60_000;
const chimed = new Set<string>();
let chime: ReturnType<typeof setTimeout> | undefined;

/** Rings once for each task whose alert window has opened, then sleeps until the next window opens. */
function scheduleChime() {
  clearTimeout(chime);
  const { taskAlerts, taskAlertLead } = useSettings.getState();
  if (!taskAlerts) return;
  const lead = taskAlertLead * 60_000;
  const now = Date.now();
  const { tasks } = useTasks.getState();
  const due = tasks.filter((t) => isDue(t, now, lead) && !chimed.has(t.id));
  for (const t of due) chimed.add(t.id);
  if (due.length) ringBell();
  const opens = tasks.flatMap((t) => (t.completedAt === null && t.deadline !== null && t.deadline - lead > now ? [t.deadline - lead] : []));
  // Capped because setTimeout fires at once past about 24.8 days, which would spin this.
  if (opens.length) chime = setTimeout(scheduleChime, Math.min(Math.min(...opens) - now, MAX_WAIT));
}

interface Shelf {
  files: string[];
  /** Text and links pinned from the clipboard, newest first. */
  notes: string[];
  add: (paths: string[]) => void;
  remove: (paths: string[]) => void;
  pin: (text: string) => void;
  unpin: (text: string) => void;
}

/** Files on the shelf, newest first, kept across restarts like the Mac's ShelfPersistenceService. */
export const useShelf = create<Shelf>()(
  persist(
    (set) => ({
      files: [],
      notes: [],
      add: (paths) => set((s) => ({ files: [...paths.filter((p) => !s.files.includes(p)), ...s.files] })),
      remove: (paths) => set((s) => ({ files: s.files.filter((f) => !paths.includes(f)) })),
      pin: (text) => set((s) => ({ notes: [text, ...s.notes.filter((n) => n !== text)] })),
      unpin: (text) => set((s) => ({ notes: s.notes.filter((n) => n !== text) })),
    }),
    { name: 'visor-shelf' },
  ),
);

// Each monitor's island is its own webview; a drop on one shows on all.
window.addEventListener('storage', (e) => {
  if (e.key === 'visor-shelf') void useShelf.persist.rehydrate();
  if (e.key === 'visor-timer') void useIsland.persist.rehydrate();
});

const trackKey = (m: { title: string; artist: string } | null) => (m ? `${m.title}|${m.artist}` : '');
const defaultOutput = (s: { outputs: { id: string; default: boolean }[] }) => s.outputs.find((o) => o.default)?.id;

/** Turns system changes into the closed island's live activities. Each island runs its own. */
export function startTransients() {
  const { flash } = useIsland.getState();
  scheduleRing(useIsland.getState().timerEnd);
  useIsland.subscribe((s, prev) => {
    if (s.timerEnd !== prev.timerEnd) scheduleRing(s.timerEnd);
  });
  // Every island shows a due task, but only the first monitor's chimes for it, as with the timer.
  if (getCurrentWindow().label.endsWith('-0')) {
    scheduleChime();
    useTasks.subscribe(scheduleChime);
    useSettings.subscribe(scheduleChime);
  }
  const settings = useSettings.getState;
  const volume = () => {
    const s = useSystem.getState();
    if (settings().replaceHud && settings().hudControls !== 'brightness') flash({ kind: 'hud', hud: 'volume', value: s.volume, muted: s.muted });
  };

  useSystem.subscribe((s, prev) => {
    // The first state is how things are, not a change.
    if (!prev.ready) return;
    // A new output brings its own volume with it; that's a switch, not a change to show.
    if ((s.volume !== prev.volume || s.muted !== prev.muted) && defaultOutput(s) === defaultOutput(prev)) volume();
    if (s.brightness !== null && prev.brightness !== null && s.brightness !== prev.brightness && settings().replaceHud && settings().hudControls !== 'volume') {
      flash({ kind: 'hud', hud: 'brightness', value: s.brightness, muted: false });
    }
    if (s.battery && prev.battery && s.battery.plugged !== prev.battery.plugged) {
      flash({ kind: 'battery', plugged: s.battery.plugged, level: s.battery.level }, 3000);
    }
    const [now, was] = [s.battery, prev.battery];
    if (now && was && !now.plugged && LOW_BATTERY.some((at) => was.level > at && now.level <= at)) {
      flash({ kind: 'battery', plugged: false, level: now.level }, ERROR_MS);
    }
    if (prev.locked && !s.locked) flash({ kind: 'unlock' }, 1200);
    if (s.media && trackKey(s.media) !== trackKey(prev.media) && settings().sneakPeek && !useIsland.getState().open) {
      flash({ kind: 'peek' }, PEEK_MS);
    }
    const device = settings().deviceAnimation ? connectedDevice(prev.outputs, s.outputs) : null;
    if (device) flash({ kind: 'device', ...device }, DEVICE_MS);
  });

  window.addEventListener('visor-error', (e) => {
    if (e instanceof CustomEvent && typeof e.detail === 'string') flash({ kind: 'error', text: e.detail }, ERROR_MS);
  });

  // The tray's Start a timer, sent to one island; the rest follow through the shared timer.
  void getCurrentWebviewWindow().listen<number>('start-timer', (e) => useIsland.getState().startTimer(e.payload));

  // At 0 or 100% the level doesn't change, but the HUD still answers the key.
  void listen('volume-key', volume);
  void listen<string>('screenshot', (e) => {
    if (!settings().catchScreenshots) return;
    useShelf.getState().add([e.payload]);
    flash({ kind: 'screenshot' }, PEEK_MS);
  });
}
