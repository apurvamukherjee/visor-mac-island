import { describe, expect, it } from 'vitest';
import { isCall, isDevServer, programName } from './programs';

describe('isDevServer', () => {
  it('keeps what you started', () => {
    expect(isDevServer('C:\\Program Files\\nodejs\\node.exe')).toBe(true);
    expect(isDevServer('C:\\Users\\me\\AppData\\Local\\Programs\\Python\\Python312\\python.exe')).toBe(true);
    expect(isDevServer('C:\\Program Files\\Docker\\Docker\\resources\\com.docker.backend.exe')).toBe(true);
  });
  it('leaves out Windows, unknown owners and desktop apps', () => {
    expect(isDevServer('C:\\Windows\\System32\\svchost.exe')).toBe(false);
    expect(isDevServer('')).toBe(false);
    expect(isDevServer('C:\\Users\\me\\AppData\\Roaming\\Spotify\\Spotify.exe')).toBe(false);
  });
  it('names a program by its file', () => expect(programName('C:\\Program Files\\nodejs\\node.exe')).toBe('node'));
});

describe('isCall', () => {
  it('knows call apps and browsers from the mic record', () => {
    expect(isCall(['zoom.exe'])).toBe(true);
    expect(isCall(['msteams_8wekyb3d8bbwe'])).toBe(true);
    expect(isCall(['chrome.exe'])).toBe(true);
    expect(isCall(['audacity.exe'])).toBe(false);
    expect(isCall([])).toBe(false);
  });
});
