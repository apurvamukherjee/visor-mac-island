// The Mac's AgentConnectors, as text in and text out: Rust reads and writes the two files
// (src-tauri/src/dev.rs), these decide what goes in. Every change is additive and undoable.

/** Which hook says what to the island; see parseArgs' `agent claude`. */
export const CLAUDE_EVENTS = ['UserPromptSubmit', 'PostToolUse', 'Notification', 'Stop', 'SessionEnd'] as const;
const MARKER = 'agent claude';
const CODEX_MARKER = '"agent", "codex"';

export class ConnectorError extends Error {}

/** Forward slashes: the hook runs under Git Bash or cmd, and both take them. */
export const hookCommand = (exe: string) => `"${exe.replaceAll('\\', '/')}" ${MARKER}`;
// A TOML literal string, so a Windows path's backslashes stay as they are.
export const codexLine = (exe: string) => `notify = ['${exe}', "agent", "codex"]`;

type Json = Record<string, unknown>;
const isObject = (v: unknown): v is Json => typeof v === 'object' && v !== null && !Array.isArray(v);
const list = (v: unknown): unknown[] => (Array.isArray(v) ? v : []);

function parse(text: string | null): Json {
  if (!text?.trim()) return {};
  let value: unknown;
  try {
    value = JSON.parse(text);
  } catch (e) {
    throw new ConnectorError(`~/.claude/settings.json isn't valid JSON, so it was left alone (${e instanceof Error ? e.message : String(e)}).`);
  }
  if (!isObject(value)) throw new ConnectorError("~/.claude/settings.json isn't a JSON object, so it was left alone.");
  return value;
}

const ours = (group: unknown) => isObject(group) && list(group.hooks).some((h) => isObject(h) && typeof h.command === 'string' && h.command.includes(MARKER));

export function isClaudeConnected(text: string | null) {
  const hooks = parse(text).hooks;
  return isObject(hooks) && CLAUDE_EVENTS.every((e) => list(hooks[e]).some(ours));
}

/** Adds one hook per event beside whatever hooks are already there. */
export function withClaudeHooks(text: string | null, exe: string) {
  const settings = parse(text);
  const hooks: Json = isObject(settings.hooks) ? { ...settings.hooks } : {};
  for (const event of CLAUDE_EVENTS) {
    const groups = list(hooks[event]);
    if (!groups.some(ours)) hooks[event] = [...groups, { hooks: [{ type: 'command', command: hookCommand(exe), timeout: 5 }] }];
  }
  return JSON.stringify({ ...settings, hooks }, null, 2) + '\n';
}

/** Takes out only Visor's hooks, and any group or event they leave empty. */
export function withoutClaudeHooks(text: string | null) {
  const settings = parse(text);
  if (!isObject(settings.hooks)) return text ?? '';
  const events = settings.hooks;
  const hooks = Object.fromEntries(
    Object.entries(events).flatMap(([event, groups]) => {
      if (!(CLAUDE_EVENTS as readonly string[]).includes(event)) return [[event, groups]];
      const kept = list(groups).flatMap((g) => {
        if (!isObject(g)) return [g];
        const left = list(g.hooks).filter((h) => !(isObject(h) && typeof h.command === 'string' && h.command.includes(MARKER)));
        return left.length ? [{ ...g, hooks: left }] : [];
      });
      return kept.length ? [[event, kept]] : [];
    }),
  );
  const rest = Object.fromEntries(Object.entries(settings).filter(([k]) => k !== 'hooks'));
  return JSON.stringify(Object.keys(hooks).length ? { ...rest, hooks } : rest, null, 2) + '\n';
}

export const isCodexConnected = (text: string | null) => text?.includes(CODEX_MARKER) ?? false;

/** Codex runs one notify program. When there's one already it's yours: the line to paste comes back instead. */
export function withCodexNotify(text: string | null, exe: string): { text: string } | { manual: string } {
  const line = codexLine(exe);
  const current = text ?? '';
  if (isCodexConnected(current)) return { text: current };
  if (current.split(/\r?\n/).some((l) => /^\s*notify\s*=/.test(l))) return { manual: line };
  // A top-level key has to come before the first [table], so it goes first.
  return { text: `${line}\n${current}` };
}

export const withoutCodexNotify = (text: string | null) =>
  (text ?? '')
    .split('\n')
    .filter((l) => !l.includes(CODEX_MARKER))
    .join('\n');
