import { describe, expect, it } from 'vitest';
import { CLAUDE_EVENTS, ConnectorError, isClaudeConnected, isCodexConnected, withClaudeHooks, withCodexNotify, withoutClaudeHooks, withoutCodexNotify } from './connectors';

const EXE = 'C:\\Users\\me\\AppData\\Local\\Visor\\Visor.exe';
const theirs = { type: 'command', command: 'npx prettier --write', timeout: 30 };
const existing = JSON.stringify({ model: 'opus', hooks: { Stop: [{ hooks: [theirs] }], PreToolUse: [{ matcher: 'Bash', hooks: [theirs] }] } });

describe('Claude Code hooks', () => {
  it('adds a hook per event beside the ones already there', () => {
    const out = JSON.parse(withClaudeHooks(existing, EXE)) as { model: string; hooks: Record<string, { hooks: { command: string }[] }[]> };
    expect(out.model).toBe('opus');
    expect(out.hooks.PreToolUse).toHaveLength(1);
    expect(out.hooks.Stop).toHaveLength(2);
    expect(out.hooks.Stop?.[1]?.hooks[0]?.command).toBe('"C:/Users/me/AppData/Local/Visor/Visor.exe" agent claude');
    for (const e of CLAUDE_EVENTS) expect(out.hooks[e]).toBeDefined();
    expect(isClaudeConnected(JSON.stringify(out))).toBe(true);
  });
  it('connects twice without doubling up', () => {
    const once = withClaudeHooks(existing, EXE);
    expect(withClaudeHooks(once, EXE)).toBe(once);
  });
  it('starts a file that does not exist yet', () => expect(isClaudeConnected(withClaudeHooks(null, EXE))).toBe(true));
  it('takes out only its own hooks', () => {
    const back = JSON.parse(withoutClaudeHooks(withClaudeHooks(existing, EXE))) as unknown;
    expect(back).toEqual(JSON.parse(existing));
    expect(JSON.parse(withoutClaudeHooks(withClaudeHooks('{}', EXE)))).toEqual({});
  });
  it('leaves a file it cannot read alone', () => {
    expect(() => withClaudeHooks('{ nope', EXE)).toThrow(ConnectorError);
    expect(() => withClaudeHooks('[1]', EXE)).toThrow(ConnectorError);
  });
});

describe('Codex notify', () => {
  it('goes first, before any table', () => {
    const r = withCodexNotify('[mcp_servers.x]\ncommand = "y"\n', EXE);
    expect(r).toEqual({ text: `notify = ['${EXE}', "agent", "codex"]\n[mcp_servers.x]\ncommand = "y"\n` });
    if ('text' in r) {
      expect(isCodexConnected(r.text)).toBe(true);
      expect(withoutCodexNotify(r.text)).toBe('[mcp_servers.x]\ncommand = "y"\n');
    }
  });
  it("hands back the line when there's a notify program already", () => {
    expect(withCodexNotify('notify = ["say"]\n', EXE)).toEqual({ manual: `notify = ['${EXE}', "agent", "codex"]` });
  });
});
