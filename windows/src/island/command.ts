// The Windows side of the Mac's VisorCommand: `visor://` links and Visor.exe's arguments both
// become one Command, handled in commands.ts. A web page can open a `visor://` link, so nothing
// here deletes, kills or reads files, and text is capped.

export type Style = 'info' | 'success' | 'error';
export type AgentEvent = 'working' | 'waiting' | 'done' | 'failed' | 'end';
export type CommandTab = 'home' | 'shelf' | 'dev';
/** A fraction, or a word for a run with no fraction to show. */
export type Progress = number | 'busy' | 'done' | 'failed';

export type Command =
  | { kind: 'notify'; title: string; subtitle: string | null; style: Style; sound: boolean }
  | { kind: 'progress'; id: string; progress: Progress; title: string | null }
  | { kind: 'agent'; id: string; source: string; event: AgentEvent; project: string | null; message: string | null }
  | { kind: 'timer'; minutes: number | null }
  | { kind: 'task'; text: string }
  | { kind: 'open'; tab: CommandTab }
  | { kind: 'peek' }
  | { kind: 'join' }
  | { kind: 'settings'; pane: string | null; anchor: string | null };

export const MAX_TEXT = 140;
const STYLES: readonly Style[] = ['info', 'success', 'error'];
const EVENTS: readonly AgentEvent[] = ['working', 'waiting', 'done', 'failed', 'end'];
const TABS: readonly CommandTab[] = ['home', 'shelf', 'dev'];

const pick = <T extends string>(list: readonly T[], value: string | null | undefined) => list.find((v) => v === value?.toLowerCase()) ?? null;

function text(value: string | null | undefined) {
  const trimmed = value?.trim();
  return trimmed ? trimmed.slice(0, MAX_TEXT) : null;
}

// An id keys an activity; kept short and printable.
// eslint-disable-next-line no-control-regex
const identifier = (value: string | null | undefined) => text(value)?.replace(/[\u0000-\u001f\u007f]/g, '').slice(0, 64) || null;

function progressOf(raw: string | null): Progress | null {
  switch (raw?.toLowerCase()) {
    case undefined:
      return null;
    case 'busy':
    case 'start':
      return 'busy';
    case 'done':
      return 'done';
    case 'failed':
    case 'fail':
    case 'error':
      return 'failed';
  }
  const n = Number(raw);
  return raw !== null && raw.trim() !== '' && Number.isFinite(n) ? Math.min(Math.max(n, 0), 1) : null;
}

function minutesOf(raw: string | null) {
  const n = Number(raw);
  return Number.isInteger(n) && n >= 1 && n <= 600 ? n : null;
}

const flag = (value: string | null) => value !== null && ['1', 'true', 'yes', ''].includes(value.toLowerCase());

export function parseUrl(link: string): Command | null {
  let url: URL;
  try {
    url = new URL(link);
  } catch {
    return null;
  }
  if (url.protocol !== 'visor:') return null;
  const q = (key: string) => text(url.searchParams.get(key));
  const path = decodeURIComponent(url.pathname).replace(/^\/+|\/+$/g, '');
  switch (url.hostname.toLowerCase()) {
    case 'notify': {
      const title = q('title');
      return title ? { kind: 'notify', title, subtitle: q('subtitle'), style: pick(STYLES, q('style')) ?? 'info', sound: flag(url.searchParams.get('sound')) } : null;
    }
    case 'progress': {
      const id = identifier(url.searchParams.get('id'));
      const progress = progressOf(q('value'));
      return id && progress !== null ? { kind: 'progress', id, progress, title: q('title') } : null;
    }
    case 'agent': {
      const id = identifier(url.searchParams.get('id'));
      const event = pick(EVENTS, q('event'));
      return id && event ? { kind: 'agent', id, source: q('source') ?? 'generic', event, project: q('project'), message: q('message') } : null;
    }
    case 'timer': {
      if (q('minutes') !== null) {
        const minutes = minutesOf(q('minutes'));
        return minutes ? { kind: 'timer', minutes } : null;
      }
      return q('cancel') !== null || path === 'cancel' ? { kind: 'timer', minutes: null } : null;
    }
    case 'task': {
      const t = q('text');
      return t ? { kind: 'task', text: t } : null;
    }
    case 'open':
      return { kind: 'open', tab: pick(TABS, q('tab') ?? path) ?? 'home' };
    case 'peek':
      return { kind: 'peek' };
    case 'join':
      return { kind: 'join' };
    case 'settings':
      return { kind: 'settings', pane: path ? path.toLowerCase() : null, anchor: text(decodeURIComponent(url.hash.slice(1))) };
  }
  return null;
}

/** Splits `--name value` options and `--flag`s from the positional words, as the Mac's `visor` tool does. */
function split(raw: string[], flags: string[]) {
  const words: string[] = [];
  const options = new Map<string, string>();
  const set = new Set<string>();
  for (let i = 0; i < raw.length; i++) {
    const a = raw[i] ?? '';
    const next = raw[i + 1];
    if (a.startsWith('--') && a.length > 2) {
      const name = a.slice(2);
      if (flags.includes(name)) set.add(name);
      else if (next !== undefined) {
        options.set(name, next);
        i++;
      }
    } else words.push(a);
  }
  return { words, opt: (k: string) => options.get(k) ?? null, flag: (k: string) => set.has(k) };
}

const folder = (path: unknown) => (typeof path === 'string' && path ? (path.split(/[\\/]/).filter(Boolean).pop() ?? null) : null);

function json(raw: string | undefined): Record<string, unknown> {
  if (!raw?.trimStart().startsWith('{')) return {};
  try {
    const value: unknown = JSON.parse(raw);
    return typeof value === 'object' && value !== null ? (value as Record<string, unknown>) : {};
  } catch {
    // A hook that sent something other than JSON still reports, just without its details.
    return {};
  }
}

const str = (v: unknown) => (typeof v === 'string' ? v : null);

/** Claude Code's hook event, from the JSON it pipes in; null when the event needs nothing shown. */
function claudeEvent(hook: Record<string, unknown>): AgentEvent | null {
  switch (str(hook.hook_event_name)) {
    case 'UserPromptSubmit':
    case 'PostToolUse':
    case 'SessionStart':
      return 'working';
    case 'Notification': {
      // Only a question or a permission needs you; the idle nudge after a finished turn would hold the island for nothing.
      const idle = hook.notification_type === 'idle_prompt' || /waiting for your input/i.test(str(hook.message) ?? '');
      return idle ? null : 'waiting';
    }
    case 'Stop':
      return 'done';
    case 'SessionEnd':
      return 'end';
  }
  return null;
}

function agent(raw: string[], cwd: string | null): Command | null {
  const a = split(raw, []);
  const [sourceWord, ...rest] = a.words;
  const source = sourceWord?.toLowerCase();
  if (!source) return null;
  // Claude Code pipes its hook JSON on stdin, which Visor.exe passes on as the last word; Codex passes it as one.
  const payload = json(rest.at(-1));
  let event = pick(EVENTS, rest[0]);
  let id = identifier(a.opt('id'));
  let project = text(a.opt('project'));
  let message = text(a.opt('message'));
  if (source === 'claude') {
    event ??= claudeEvent(payload);
    id ??= identifier(str(payload.session_id));
    project ??= folder(payload.cwd);
    message ??= text(str(payload.message));
  } else if (source === 'codex') {
    if (payload.type === 'agent-turn-complete' || !event) event = 'done';
    id ??= identifier(str(payload['thread-id']) ?? str(payload['turn-id']));
    project ??= folder(payload.cwd);
    message ??= text(str(payload['last-assistant-message']));
  }
  project ??= folder(cwd);
  if (!event) return null;
  return { kind: 'agent', id: id ?? `${source}:${project ?? ''}`, source, event, project, message };
}

/** Visor.exe's arguments, or one `visor://` link as Windows hands it over; `cwd` is the caller's folder. */
export function parseArgs(args: string[], cwd: string | null = null): Command | null {
  const [verb, ...rest] = args;
  if (!verb) return null;
  if (verb.toLowerCase().startsWith('visor:')) return parseUrl(verb);
  switch (verb.toLowerCase()) {
    case 'notify': {
      const a = split(rest, ['sound']);
      const title = text(a.words.join(' '));
      const style = pick(STYLES, a.opt('style') ?? 'info');
      return title && style ? { kind: 'notify', title, subtitle: text(a.opt('subtitle')), style, sound: a.flag('sound') } : null;
    }
    case 'progress': {
      const a = split(rest, []);
      const progress = progressOf(a.words[0] ?? null);
      const id = identifier(a.opt('id')) ?? folder(cwd) ?? 'visor';
      return progress === null ? null : { kind: 'progress', id, progress, title: text(a.opt('title')) };
    }
    case 'agent':
      return agent(rest, cwd);
    case 'timer':
      if (rest[0] === 'cancel') return { kind: 'timer', minutes: null };
      return ((m) => (m ? { kind: 'timer', minutes: m } : null))(minutesOf(rest[0] ?? null));
    case 'task': {
      const t = text(rest.join(' '));
      return t ? { kind: 'task', text: t } : null;
    }
    case 'open':
      return ((tab) => (tab ? { kind: 'open', tab } : null))(pick(TABS, rest[0] ?? 'home'));
    case 'peek':
      return { kind: 'peek' };
    case 'join':
      return { kind: 'join' };
    case 'settings':
      return { kind: 'settings', pane: rest[0]?.toLowerCase() ?? null, anchor: rest[1] ?? null };
  }
  return null;
}
