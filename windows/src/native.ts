import { invoke } from '@tauri-apps/api/core';
import { listen } from '@tauri-apps/api/event';
import { create } from 'zustand';

// Mirrors src-tauri/src/state.rs.
export interface Media {
  app: string;
  title: string;
  artist: string;
  album: string;
  playing: boolean;
  canSeek: boolean;
  position: number;
  duration: number;
  updatedAt: number;
  cover: number;
  /** Null when the player has no shuffle or repeat to offer. */
  shuffle: boolean | null;
  repeat: 'none' | 'track' | 'list' | null;
}
export interface Battery {
  level: number;
  charging: boolean;
  plugged: boolean;
  saver: boolean;
  /** Minutes left on battery, as Windows estimates them; null while plugged in or still estimating. */
  remaining: number | null;
}
export interface Output {
  id: string;
  name: string;
  default: boolean;
}
export interface SystemState {
  media: Media | null;
  volume: number;
  muted: boolean;
  brightness: number | null;
  battery: Battery | null;
  locked: boolean;
  camera: boolean;
  mic: boolean;
  /** The apps holding the mic: a Store app's package name or a desktop app's file name, lowercased. */
  micApps: string[];
  accent: string;
  outputs: Output[];
  downloading: boolean;
  fahrenheit: boolean;
  hour24: boolean;
}

export const useSystem = create<SystemState & { ready: boolean }>()(() => ({
  ready: false,
  media: null,
  volume: 0,
  muted: false,
  brightness: null,
  battery: null,
  locked: false,
  camera: false,
  mic: false,
  micApps: [],
  accent: '#0078d4',
  outputs: [],
  downloading: false,
  fahrenheit: false,
  hour24: false,
}));

/** Commands fail with a message string. Nothing here can recover, so it's logged, and the islands say it out loud. */
export function report(e: unknown) {
  console.error('visor:', e);
  const text = typeof e === 'string' ? e : e instanceof Error ? e.message : String(e);
  window.dispatchEvent(new CustomEvent('visor-error', { detail: text }));
  invoke('log', { message: text }).catch((failed: unknown) => console.error('visor: logging failed', failed));
}

export function startSystem() {
  void listen<SystemState>('state', (e) => useSystem.setState({ ...e.payload, ready: true }));
  invoke<SystemState>('get_state').then((s) => useSystem.setState({ ...s, ready: true }), report);
}

export type MediaAction =
  | { kind: 'toggle' }
  | { kind: 'next' }
  | { kind: 'previous' }
  | { kind: 'seek'; seconds: number }
  | { kind: 'shuffle' }
  | { kind: 'repeat' };
export const media = (action: MediaAction) => invoke('media', { action });
export const mediaCover = () => invoke<ArrayBuffer>('media_cover');
export const setVolume = (level: number) => invoke('set_volume', { level });
export const setOutput = (id: string) => invoke('set_output', { id });

export const thumbnail = (path: string) => invoke<ArrayBuffer>('thumbnail', { path });
export const openTarget = (target: string) => invoke('open', { target });
export const reveal = (path: string) => invoke('reveal', { path });
export const startDrag = (paths: string[]) => invoke('start_drag', { paths });
export const share = (paths: string[]) => invoke('share', { paths });

export type ImageFormat = 'png' | 'jpeg' | 'bmp' | 'tiff' | 'gif';
export const convertImage = (path: string, format: ImageFormat) => invoke<string>('convert_image', { path, format });
export const copyText = (path: string) => invoke('copy_text', { path });
export const imagesToPdf = (paths: string[]) => invoke<string>('images_to_pdf', { paths });
export const pdfToImages = (path: string) => invoke<string[]>('pdf_to_images', { path });

export const fetchText = (url: string) => invoke<string>('fetch_text', { url });
export const showSettings = () => invoke('show_settings');
export const showTasks = () => invoke('show_tasks');
export const showLog = () => invoke('show_log');

export const copyToClipboard = (text: string) => invoke('copy_to_clipboard', { text });
export const cliStatus = () => invoke<string | null>('cli_status');
export const cliInstall = () => invoke<string>('cli_install');
export const cliRemove = () => invoke('cli_remove');
export const exePath = () => invoke<string>('exe_path');
export type AgentFile = 'claude' | 'codex';
export const readAgentFile = (which: AgentFile) => invoke<string | null>('read_agent_file', { which });
export const writeAgentFile = (which: AgentFile, text: string) => invoke('write_agent_file', { which, text });
export interface ListeningPort {
  port: number;
  pid: number;
  /** Empty when Windows won't say: another user's or a protected process. */
  path: string;
}
export const ports = () => invoke<ListeningPort[]>('ports');
export const stopProcess = (pid: number) => invoke('stop_process', { pid });

/** The settings Rust acts on; see src-tauri/src/prefs.rs. */
export interface NativeSettings {
  replaceHud: boolean;
  hideFromCapture: boolean;
  hideInFullscreen: boolean;
  launchAtLogin: boolean;
  edgeGlow: boolean;
  clipboardHistory: boolean;
}
export const applySettings = (settings: NativeSettings) => invoke('apply_settings', { settings });
