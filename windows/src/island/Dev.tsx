import { useRef, useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { useNow } from '../../../website/src/os/useNow';
import { copyToClipboard, openTarget, ports, report, showSettings, stopProcess, type ListeningPort } from '../native';
import { useSettings } from '../settings/store';
import { took, useActivity, type Activity } from './activity';
import { ActivityGlyph } from './Closed';
import { isDevServer, programName } from './programs';

// Checked only while the Dev tab is on screen; nothing runs in the background for it.
const SCAN_MS = 5000;
// Long enough that a click meant for Open or Copy never stops a server.
const HOLD_MS = 800;

function ActivityRow({ activity }: { activity: Activity }) {
  const now = useNow(30_000).getTime();
  const ago = took(now - activity.updatedAt);
  return (
    <li className="dev-row">
      <ActivityGlyph activity={activity} />
      <span className="dev-row-text">
        <b>{activity.title}</b>
        <small>{[activity.message, `${ago} ago`].filter(Boolean).join(' · ')}</small>
      </span>
    </li>
  );
}

function HoldToStop({ port, onStopped }: { port: ListeningPort; onStopped: () => void }) {
  const [holding, setHolding] = useState(false);
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined);
  const cancel = () => {
    clearTimeout(timer.current);
    setHolding(false);
  };
  return (
    <button
      className={`dev-btn is-stop${holding ? ' is-holding' : ''}`}
      style={{ '--hold': `${HOLD_MS}ms` } as React.CSSProperties}
      title="Hold to stop"
      aria-label={`Stop ${programName(port.path)} on port ${port.port}, press and hold`}
      onPointerDown={() => {
        setHolding(true);
        timer.current = setTimeout(() => {
          setHolding(false);
          stopProcess(port.pid).then(onStopped, report);
        }, HOLD_MS);
      }}
      onPointerUp={cancel}
      onPointerLeave={cancel}
      onKeyDown={(e) => {
        // The keyboard has no hold; Shift+Enter is the deliberate press instead.
        if (e.key === 'Enter' && e.shiftKey) stopProcess(port.pid).then(onStopped, report);
      }}
    >
      <svg viewBox="0 0 20 20" width="20" height="20" aria-hidden>
        <circle className="dev-hold-ring" cx="10" cy="10" r="8.5" pathLength="100" />
        <rect x="7" y="7" width="6" height="6" rx="1" />
      </svg>
    </button>
  );
}

function ServerRow({ port, onStopped }: { port: ListeningPort; onStopped: () => void }) {
  const [copied, setCopied] = useState(false);
  const url = `http://localhost:${port.port}`;
  return (
    <li className="dev-row">
      <i className="dev-dot" aria-hidden />
      <span className="dev-row-text">
        <b className="dev-port">:{port.port}</b>
        <small>{programName(port.path)}</small>
      </span>
      <button className="dev-btn" title="Open in the browser" aria-label={`Open ${url}`} onClick={() => openTarget(url).catch(report)}>
        ↗
      </button>
      <button
        className="dev-btn"
        title="Copy the address"
        aria-label={`Copy ${url}`}
        onClick={() =>
          copyToClipboard(url).then(() => {
            setCopied(true);
            setTimeout(() => setCopied(false), 1200);
          }, report)
        }
      >
        {copied ? '✓' : '⧉'}
      </button>
      <HoldToStop port={port} onStopped={onStopped} />
    </li>
  );
}

export function Dev() {
  const recent = useActivity((s) => s.recent);
  const live = useActivity((s) => s.live);
  const set = useSettings((s) => s.set);
  const servers = useQuery({ queryKey: ['ports'], queryFn: ports, refetchInterval: SCAN_MS, select: (all) => all.filter((p) => isDevServer(p.path)) });
  // The live copy is current; recent keeps the ones that have finished and gone.
  const rows = recent.map((r) => live.find((l) => l.id === r.id && l.startedAt === r.startedAt) ?? r);

  return (
    <div className="dev">
      <section className="dev-col" aria-label="Activity">
        <h3>Activity</h3>
        {rows.length ? (
          <ul>
            {rows.map((a) => (
              <ActivityRow key={`${a.id}${a.startedAt}`} activity={a} />
            ))}
          </ul>
        ) : (
          <button
            className="dev-empty"
            onClick={() => {
              set({ settingsPane: 'developer', settingsAnchor: '' });
              showSettings().catch(report);
            }}
          >
            Connect Claude Code or Codex ›
          </button>
        )}
      </section>
      <section className="dev-col" aria-label="Servers">
        <h3>Servers</h3>
        {servers.data?.length ? (
          <ul>
            {servers.data.map((p) => (
              <ServerRow key={`${p.port}-${p.pid}`} port={p} onStopped={() => void servers.refetch()} />
            ))}
          </ul>
        ) : (
          <p className="dev-empty">{servers.isError ? "Couldn't read the ports" : 'Nothing listening on localhost'}</p>
        )}
      </section>
    </div>
  );
}
