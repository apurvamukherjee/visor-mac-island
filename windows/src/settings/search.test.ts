import { describe, expect, it } from 'vitest';
import settings from './Settings.tsx?raw';
import developer from './Developer.tsx?raw';
import { search, SETTINGS } from './search';

const sources = settings + developer;

describe('the settings index', () => {
  it('still has a row, id and title, for every entry', () => {
    const missing = SETTINGS.filter((e) => !(sources.includes(`flag="${e.id}"`) || sources.includes(`id="setting-${e.id}"`)) || !sources.includes(e.title));
    expect(missing.map((e) => e.id)).toEqual([]);
  });
  it('lists every switch', () => {
    const flags = [...settings.matchAll(/<Toggle\s+flag="(\w+)"/g)].map((m) => m[1]);
    expect(flags.filter((f) => !SETTINGS.some((e) => e.id === f))).toEqual([]);
  });
});

describe('search', () => {
  it('finds rows by title or keyword, title matches first', () => {
    expect(search('glow')[0]?.id).toBe('edgeGlow');
    expect(search('zoom').map((e) => e.id)).toEqual(expect.arrayContaining(['callPause', 'meetingAlerts']));
    expect(search('mic call')[0]?.id).toBe('callPause');
    expect(search('   ')).toEqual([]);
  });
});
