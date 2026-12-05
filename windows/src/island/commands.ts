import { create } from 'zustand';
import { getVersion } from '@tauri-apps/api/app';
import { listen } from '@tauri-apps/api/event';
import { getCurrentWindow } from '@tauri-apps/api/window';
import { ringBell } from '../../../website/src/notch/bell';
import { media, report, showSettings, useSystem } from '../native';
import { useSettings, type PaneId } from '../settings/store';
import { useTasks } from '../tasks/store';
import { useActivity } from './activity';
import { parseArgs, type Command } from './command';
import { isCall } from './programs';
import { useIsland } from './store';

// Every island hears every command and shows it; only the first monitor's acts on it (starts the
// timer, adds the task, opens Settings), as only it rings the timer's bell.
const lead = () => getCurrentWindow().label.endsWith('-0');

const PANES: Record<string, PaneId> = {
  general: 'general',
  music: 'music',
  media: 'music',
  calendar: 'calendar',
  shelf: 'shelf',
  extras: 'extras',
  developer: 'developer',
  about: 'about',
};

export function run(c: Command, acts: boolean) {
  const activity = useActivity.getState();
  switch (c.kind) {
    case 'notify':
      if (activity.notify({ title: c.title, subtitle: c.subtitle, style: c.style, attention: false }) && c.sound && acts) ringBell();
      return;
    case 'progress':
      return activity.progress(c.id, c.progress, c.title);
    case 'agent':
      activity.agent(c.id, c.source, c.event, c.project, c.message);
      return;
    case 'peek':
      if (useSystem.getState().media) useIsland.getState().flash({ kind: 'peek' }, 3000);
      return;
    case 'task':
      activity.notify({ title: 'Added to Tasks', subtitle: c.text, style: 'success', attention: false });
      break;
  }
  if (!acts) return;
  switch (c.kind) {
    case 'timer':
      return c.minutes === null ? useIsland.getState().stopTimer() : useIsland.getState().startTimer(c.minutes);
    case 'task':
      if (useTasks.getState().tasks.length === 0) useSettings.getState().set({ showTasks: true });
      return useTasks.getState().add({ title: c.text, priority: 'medium', deadline: null });
    case 'open':
      return useIsland.getState().setTab(c.tab === 'dev' && !useSettings.getState().devTab ? 'home' : c.tab);
    case 'join':
      // Island.tsx holds the call, from the calendar query.
      return void window.dispatchEvent(new Event('visor-join'));
    case 'settings':
      useSettings.getState().set({ settingsPane: (c.pane && PANES[c.pane]) || 'general', settingsAnchor: c.anchor ?? '' });
      return void showSettings().catch(report);
  }
}

/** What you copied lately, newest first; in memory only, as on the Mac. Pinning puts one on the shelf. */
export const useClipboard = create<{ entries: { text: string; at: number }[]; remove: (text: string) => void }>()((set) => ({
  entries: [],
  remove: (text) => set((s) => ({ entries: s.entries.filter((e) => e.text !== text) })),
}));
const CLIPS = 20;

// The Mac's CallAudioGuard waits this long after the mic goes off, so a blip doesn't restart the music.
const RESUME_MS = 5000;

/** Pauses music when a call takes the mic, and plays it again once the mic has been off a moment. */
function startCallPause() {
  let pausedByVisor = false;
  let resume: ReturnType<typeof setTimeout> | undefined;
  const say = (title: string) => useActivity.getState().notify({ title, subtitle: null, style: 'info', attention: false });
  useSystem.subscribe((s, prev) => {
    if (!prev.ready) return;
    const mode = useSettings.getState().callPause;
    if (s.mic && !prev.mic) {
      clearTimeout(resume);
      if (mode !== 'off' && s.media?.playing && (mode === 'any' || isCall(s.micApps))) {
        pausedByVisor = true;
        if (lead()) media({ kind: 'toggle' }).catch(report);
        say('Paused for your call');
      }
    }
    // Play pressed during the call: it's yours again.
    if (pausedByVisor && s.mic && s.media?.playing && !prev.media?.playing) pausedByVisor = false;
    if (!s.mic && prev.mic && pausedByVisor) {
      clearTimeout(resume);
      resume = setTimeout(() => {
        const now = useSystem.getState();
        if (!pausedByVisor || now.mic) return;
        pausedByVisor = false;
        if (now.media && !now.media.playing) {
          if (lead()) media({ kind: 'toggle' }).catch(report);
          say('Music resumed');
        }
      }, RESUME_MS);
    }
  });
}

/** Once after an update, a word that something changed, as the Mac's WhatsNew does. Not on a first launch. */
function sayWhatsNew() {
  getVersion().then((version) => {
    const seen = useSettings.getState().lastSeenVersion;
    if (seen === version) return;
    if (seen) useActivity.getState().notify({ title: `New in Visor ${version}`, subtitle: "Settings › About › What's new", style: 'info', attention: false });
    if (lead()) useSettings.getState().set({ lastSeenVersion: version });
  }, report);
}

export function startCommands() {
  sayWhatsNew();
  void listen<{ cwd: string; args: string[] }>('visor-command', (e) => {
    const command = parseArgs(e.payload.args, e.payload.cwd || null);
    if (command) run(command, lead());
    else if (lead()) report(`Visor didn't understand: ${e.payload.args.join(' ').slice(0, 80)}`);
  });
  void listen<string>('clipboard', (e) => {
    const text = e.payload;
    useClipboard.setState((s) => ({ entries: [{ text, at: Date.now() }, ...s.entries.filter((c) => c.text !== text)].slice(0, CLIPS) }));
  });
  startCallPause();
}
