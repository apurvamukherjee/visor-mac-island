import { lazy, Suspense } from 'react';
import { icons, Padlock } from '../../../website/src/os/ControlCenter/icons';
import { useNow } from '../../../website/src/os/useNow';
import { useSystem } from '../native';
import { useSettings } from '../settings/store';
import { clock, duration, startsIn } from './format';
import { agentName, topActivity, useActivity, type Activity, type Banner } from './activity';
import { useCover, useDueTask, useMeeting } from './queries';
import pet from './pet.png';
import { useIsland, type Transient } from './store';

// three.js loads only when a device first connects.
const Device = lazy(() => import('./Device').then((m) => ({ default: m.Device })));

export const CLOSED_W = 185;
export const CLOSED_H = 32;
const WING = 50;
// A PC has no notch to hide an idle pill in: top center is where tabs and title bars sit, and
// the pill would cover them. With nothing to show it's a sliver at the screen edge until hovered.
const SLIVER = { w: 150, h: 7 };

/** The closed island's size: a sliver, the bare pill, or wider for whatever it's showing. */
export function closedSize(transient: Transient | null, hasActivity: boolean, timer: boolean, joining: boolean, due: boolean, hover: boolean, banner = false) {
  const h = CLOSED_H;
  if (banner && transient?.kind !== 'hud') return { w: 420, h };
  if (transient) {
    const w = { hud: 380, battery: 360, peek: 420, unlock: CLOSED_W + 70, screenshot: 360, device: 400, error: 420 }[transient.kind];
    return { w, h: transient.kind === 'device' ? 112 : h };
  }
  if (joining || due) return { w: 400, h };
  if (timer) return { w: CLOSED_W + 130, h };
  if (hasActivity) return { w: CLOSED_W + 2 * WING, h };
  return hover ? { w: CLOSED_W, h } : SLIVER;
}

export function Cover({ size }: { size: number }) {
  const cover = useCover();
  return (
    <span className="cover" style={{ width: size, height: size }}>
      {cover ? (
        <img src={cover} alt="" width={size} height={size} />
      ) : (
        // Sized from the cover, not inherited: a percentage font-size is of the parent's text, not the box.
        <i className="cover-empty" style={{ fontSize: Math.round(size * 0.42) }} aria-hidden>
          ♪
        </i>
      )}
    </span>
  );
}

const VISUALIZER_BARS = { bars: 4, wave: 7, dots: 4, pet: 0 } as const;

export function Visualizer({ playing }: { playing: boolean }) {
  const style = useSettings((s) => s.visualizer);
  return (
    <span
      className={`visualizer${style === 'bars' ? '' : ` is-${style}`}${playing ? '' : ' is-paused'}`}
      style={style === 'pet' ? ({ '--pet': `url(${pet})` } as React.CSSProperties) : undefined}
      aria-hidden
    >
      {Array.from({ length: VISUALIZER_BARS[style] }, (_, i) => (
        <i key={i} style={{ '--i': i } as React.CSSProperties} />
      ))}
    </span>
  );
}

/** The Mac's menu bar battery: green charging, yellow in energy saver, red at 20% and under. */
export function BatteryCell({ level, charging, saver = false }: { level: number; charging: boolean; saver?: boolean }) {
  const percent = Math.round(level * 100);
  const mood = charging ? ' is-charging' : saver ? ' is-saver' : level <= 0.2 ? ' is-low' : '';
  return (
    <span className={`battery${mood}`} role="img" aria-label={`Battery ${percent}%${charging ? ', charging' : ''}`}>
      <span aria-hidden>
        {percent}
        <small>%</small>
      </span>
      <span className="battery-cell" aria-hidden>
        {/* A sliver stays at 0% so the cell never reads as empty outline. */}
        <i style={{ width: `${Math.max(level, 0.06) * 100}%` }} />
        {charging && (
          <svg className="battery-bolt" viewBox="0 0 24 24">
            <path d="M13.5 2 4 13.5h7L10 22l9.5-11.5h-7z" />
          </svg>
        )}
      </span>
    </span>
  );
}

function Hud({ t }: { t: Extract<Transient, { kind: 'hud' }> }) {
  const value = t.muted ? 0 : t.value;
  const icon = t.hud === 'brightness' ? icons.sunLarge : t.muted || value === 0 ? icons.speaker : icons.speakerLoud;
  return (
    <div className="closed closed-hud" role="status" aria-label={`${t.hud} ${Math.round(value * 100)}%`}>
      <span className="closed-hud-icon" aria-hidden>
        {icon}
      </span>
      <span className="closed-hud-right">
        <span className="closed-hud-bar">
          <i style={{ width: `${value * 100}%` }} />
        </span>
        <span className="closed-hud-value" aria-hidden>
          {Math.round(value * 100)}
        </span>
      </span>
    </div>
  );
}

function Countdown({ end }: { end: number }) {
  const left = Math.max(0, end - useNow(500).getTime());
  return <span className="closed-timer">{clock(Math.ceil(left / 1000))}</span>;
}

/** The closed Join pill counts down to the call, then says it's on. */
function JoinPill({ start, app }: { start: Date; app: string }) {
  const now = useNow(15_000).getTime();
  return (
    <span className="closed-join-pill">
      Join {app} <small>{startsIn(start.getTime(), now)}</small>
    </span>
  );
}

/** The closed task alert counts down to the deadline, then says it's passed. */
function DuePill({ deadline }: { deadline: number }) {
  const now = useNow(15_000).getTime();
  return <span className={`closed-join-pill closed-due-pill${now > deadline ? ' is-overdue' : ''}`}>{now > deadline ? 'Overdue' : `Due ${startsIn(deadline, now)}`}</span>;
}

function DownloadRing() {
  return (
    <svg className="closed-download" viewBox="0 0 20 20" width="18" height="18" role="img" aria-label="Downloading">
      <circle cx="10" cy="10" r="8" fill="none" stroke="rgb(255 255 255 / 0.2)" strokeWidth="2.5" />
      <circle className="closed-download-ring" cx="10" cy="10" r="8" fill="none" strokeWidth="2.5" strokeLinecap="round" pathLength="100" transform="rotate(-90 10 10)" />
    </svg>
  );
}

/** `visor notify`, an agent that needs you, or Visor's own word, for a few seconds. */
function BannerLine({ banner }: { banner: Banner }) {
  const mark = banner.attention ? '✋' : banner.style === 'success' ? '✓' : banner.style === 'error' ? '✕' : 'i';
  return (
    <div className={`closed closed-peek closed-banner is-${banner.attention ? 'attention' : banner.style}`} role="status">
      <span className="closed-banner-icon" aria-hidden>
        {mark}
      </span>
      <span className="closed-peek-text">
        <b>{banner.title}</b>
        {banner.subtitle && ` · ${banner.subtitle}`}
      </span>
    </div>
  );
}

/** A build or an agent's state, beside the closed island: a ring while running, then how it ended. */
export function ActivityGlyph({ activity }: { activity: Activity }) {
  const label = `${activity.title}: ${activity.state === 'running' ? 'working' : activity.state === 'waiting' ? 'needs you' : activity.state}`;
  if (activity.state === 'running') {
    const fill = activity.fraction;
    return (
      <svg className="activity-glyph" viewBox="0 0 20 20" width="18" height="18" role="img" aria-label={label}>
        <circle cx="10" cy="10" r="8" fill="none" stroke="rgb(255 255 255 / 0.2)" strokeWidth="2.5" />
        <circle
          className={fill === null ? 'closed-download-ring' : 'activity-ring'}
          cx="10"
          cy="10"
          r="8"
          fill="none"
          strokeWidth="2.5"
          strokeLinecap="round"
          pathLength="100"
          transform="rotate(-90 10 10)"
          style={fill === null ? undefined : { strokeDasharray: `${fill * 100} 100` }}
        />
      </svg>
    );
  }
  return (
    <span className={`activity-glyph is-${activity.state}`} role="img" aria-label={label}>
      {activity.state === 'waiting' ? '!' : activity.state === 'done' ? '✓' : '✕'}
    </span>
  );
}

/** A failed action, said in the island, closed or open, since nothing else would show it. */
export function ErrorNote({ text }: { text: string }) {
  return (
    <div className="closed closed-peek closed-error" role="alert">
      <span className="closed-error-icon" aria-hidden>
        !
      </span>
      <span className="closed-peek-text">{text.charAt(0).toUpperCase() + text.slice(1)}</span>
    </div>
  );
}

export function Closed() {
  const transient = useIsland((s) => s.transient);
  const timerEnd = useIsland((s) => s.timerEnd);
  const ringing = useIsland((s) => s.ringing);
  const media = useSystem((s) => s.media);
  const battery = useSystem((s) => s.battery);
  const showDownloads = useSettings((s) => s.showDownloads);
  const downloading = useSystem((s) => s.downloading) && showDownloads;
  const meeting = useMeeting();
  const due = useDueTask();
  const banner = useActivity((s) => s.banner);
  const live = useActivity((s) => s.live);
  const activity = topActivity(live);
  const agents = live.filter((a) => a.kind === 'agent').length;

  if (banner && transient?.kind !== 'hud') return <BannerLine banner={banner} />;
  if (transient?.kind === 'unlock') {
    return (
      <div className="closed closed-lock" role="status" aria-label="Unlocked">
        <Padlock size={16} open />
      </div>
    );
  }
  if (transient?.kind === 'hud') return <Hud t={transient} />;
  if (transient?.kind === 'battery') {
    return (
      <div className="closed closed-battery" role="status">
        {/* Read live: a full battery, or one held back by Windows' charge limit, is plugged in but not charging. */}
        <span className={`closed-battery-text${transient.plugged ? ' is-charging' : transient.level <= 0.2 ? ' is-low' : ''}`}>
          {transient.plugged
            ? battery?.charging
              ? 'Charging'
              : 'Plugged in'
            : transient.level <= 0.2
              ? 'Low battery'
              : battery?.saver
                ? 'Energy saver'
                : 'On battery'}
          {/* Windows' estimate, which only settles a minute or so after unplugging; until then there's none. */}
          {!transient.plugged && battery?.remaining != null && <small> · {duration(battery.remaining)} left</small>}
        </span>
        <BatteryCell level={transient.level} charging={transient.plugged} saver={battery?.saver} />
      </div>
    );
  }
  if (transient?.kind === 'screenshot') {
    return (
      <div className="closed closed-peek" role="status">
        <span className="closed-hud-icon" aria-hidden>
          {icons.screenshot}
        </span>
        <span className="closed-peek-text">Screenshot on the shelf</span>
      </div>
    );
  }
  if (transient?.kind === 'error') return <ErrorNote text={transient.text} />;
  if (transient?.kind === 'device') {
    return (
      <div className="closed closed-device" role="status" aria-label={`${transient.name} connected`}>
        <Suspense fallback={<span className="device-model" />}>
          <Device kind={transient.device} />
        </Suspense>
        <span className="closed-device-text">
          <b>{transient.name}</b>
          <span>Connected</span>
        </span>
      </div>
    );
  }
  if (transient?.kind === 'peek' && media) {
    return (
      <div className="closed closed-peek" role="status" aria-label={`Now playing ${media.title} by ${media.artist}`}>
        <Cover size={22} />
        <span className="closed-peek-text">
          <b>{media.title}</b> · {media.artist}
        </span>
        <Visualizer playing={media.playing} />
      </div>
    );
  }
  if (meeting?.call) {
    return (
      <div className="closed closed-join" role="status">
        <span className="closed-join-title">{meeting.title}</span>
        <JoinPill start={meeting.start} app={meeting.call.app} />
      </div>
    );
  }
  if (activity?.state === 'waiting') {
    return (
      <div className="closed closed-join" role="status">
        <span className="closed-join-title">{activity.message ?? activity.title}</span>
        <span className="closed-join-pill closed-due-pill">{agentName(activity)} needs you</span>
      </div>
    );
  }
  if (due) {
    return (
      <div className="closed closed-join" role="status">
        <span className="closed-join-title">{due.title}</span>
        <DuePill deadline={due.deadline} />
      </div>
    );
  }

  // Wings: music on the left; on the right a timer, then a download, then the visualizer.
  const right = ringing ? (
    <svg className="closed-bell" viewBox="0 0 24 24" width="16" height="16" role="status" aria-label="Timer done">
      <path d="M6 9a6 6 0 0 1 12 0c0 6 2.5 8 2.5 8h-17S6 15 6 9M10 20.5a2.2 2.2 0 0 0 4 0" />
    </svg>
  ) : activity ? (
    <ActivityGlyph activity={activity} />
  ) : timerEnd ? (
    <Countdown end={timerEnd} />
  ) : downloading ? (
    <DownloadRing />
  ) : media ? (
    <Visualizer playing={media.playing} />
  ) : null;
  if (!media && !right) return null;
  return (
    <div className="closed">
      {media ? (
        <Cover size={22} />
      ) : agents > 1 ? (
        <span className="activity-count" aria-label={`${agents} agents`}>
          {agents}
        </span>
      ) : (
        <span />
      )}
      {right}
    </div>
  );
}
