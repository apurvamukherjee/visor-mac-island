import { useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { cliInstall, cliRemove, cliStatus, copyToClipboard, exePath, readAgentFile, report, writeAgentFile } from '../native';
import { isClaudeConnected, isCodexConnected, withClaudeHooks, withCodexNotify, withoutClaudeHooks, withoutCodexNotify } from './connectors';
import { Group } from './Settings';
import { useSettings } from './store';

function Snippet({ code, caption }: { code: string; caption: string }) {
  const [copied, setCopied] = useState(false);
  return (
    <div className="row row-stack">
      <span className="row-text">
        <small>{caption}</small>
      </span>
      <span className="snippet">
        <code>{code}</code>
        <button
          className="button"
          aria-label="Copy"
          onClick={() =>
            copyToClipboard(code).then(() => {
              setCopied(true);
              setTimeout(() => setCopied(false), 1200);
            }, report)
          }
        >
          {copied ? 'Copied' : 'Copy'}
        </button>
      </span>
    </div>
  );
}

/** Settings › Developer: the `visor` command, coding agents and the Dev tab. */
export function Developer() {
  const client = useQueryClient();
  const set = useSettings((s) => s.set);
  const devTab = useSettings((s) => s.devTab);
  const cli = useQuery({ queryKey: ['cli'], queryFn: cliStatus });
  const claude = useQuery({ queryKey: ['agent', 'claude'], queryFn: () => readAgentFile('claude') });
  const codex = useQuery({ queryKey: ['agent', 'codex'], queryFn: () => readAgentFile('codex') });
  const [codexLine, setCodexLine] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const act = (change: () => Promise<unknown>) =>
    change()
      .then(() => {
        setError(null);
        // What the island is for: something to show once a tool or agent is wired up.
        set({ devTab: true });
      })
      .catch((e: unknown) => {
        setError(e instanceof Error ? e.message : String(e));
        report(e);
      })
      .finally(() => void client.invalidateQueries());

  const claudeOn = claude.data !== undefined && isClaudeConnected(claude.data);
  const codexOn = codex.data !== undefined && isCodexConnected(codex.data);

  return (
    <>
      <Group>
        <label id="setting-devTab" className="row">
          <span className="row-text">
            Dev tab in the island
            <small>Builds, coding agents and the servers running on localhost, beside Home and Shelf.</small>
          </span>
          <input type="checkbox" role="switch" className="switch" checked={devTab} onChange={(e) => set({ devTab: e.target.checked })} />
        </label>
      </Group>
      <Group title="Command line">
        <div id="setting-cli" className="row">
          <span className="row-text">
            visor command
            <small>{cli.data ? `Installed at ${cli.data}` : 'Lets scripts, build tools and Stream Deck talk to the island.'}</small>
          </span>
          {cli.data ? (
            <button className="button" onClick={() => void act(cliRemove)}>
              Remove
            </button>
          ) : (
            <button className="button is-primary" onClick={() => void act(cliInstall)}>
              Install
            </button>
          )}
        </div>
        <Snippet code="visor run -- npm test" caption="Show a command's progress, and how it ended, in the island:" />
        <Snippet code="start visor://notify?title=Deployed&style=success" caption="Or a link, from anything that opens one:" />
      </Group>
      <Group title="Coding agents">
        <div id="setting-claude" className="row">
          <span className="row-text">
            Claude Code {claudeOn && <span aria-label="Connected">✓</span>}
            <small>Shows when Claude is working, needs your permission, or is done. Adds hooks to ~/.claude/settings.json and keeps a backup.</small>
          </span>
          <button
            className="button"
            disabled={claude.data === undefined}
            onClick={() =>
              void act(async () => {
                const text = await readAgentFile('claude');
                await writeAgentFile('claude', claudeOn ? withoutClaudeHooks(text) : withClaudeHooks(text, await exePath()));
              })
            }
          >
            {claudeOn ? 'Disconnect' : 'Connect'}
          </button>
        </div>
        <div id="setting-codex" className="row">
          <span className="row-text">
            Codex {codexOn && <span aria-label="Connected">✓</span>}
            <small>Shows when a Codex turn finishes. Adds a notify line to ~/.codex/config.toml.</small>
          </span>
          <button
            className="button"
            disabled={codex.data === undefined}
            onClick={() =>
              void act(async () => {
                const text = await readAgentFile('codex');
                if (codexOn) return writeAgentFile('codex', withoutCodexNotify(text));
                const result = withCodexNotify(text, await exePath());
                if ('manual' in result) return setCodexLine(result.manual);
                setCodexLine(null);
                return writeAgentFile('codex', result.text);
              })
            }
          >
            {codexOn ? 'Disconnect' : 'Connect'}
          </button>
        </div>
        {codexLine && <Snippet code={codexLine} caption="Codex already runs a notify program. To use Visor instead, replace that line with:" />}
        <Snippet code="visor agent generic working --id my-agent" caption="Any other agent: send working, waiting, done or end." />
        {error && (
          <p className="row" role="alert">
            {error}
          </p>
        )}
      </Group>
    </>
  );
}
