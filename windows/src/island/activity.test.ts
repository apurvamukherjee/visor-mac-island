import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { expiresAt, topActivity, upsert, useActivity, type Activity } from './activity';

const base: Activity = { id: 'a', kind: 'progress', title: 'Build', message: null, source: null, state: 'running', fraction: null, startedAt: 0, updatedAt: 0 };

describe('upsert', () => {
  it('updates in place and keeps what an update leaves out', () => {
    const { live, recent } = upsert([base], [base], { id: 'a', kind: 'progress', state: 'running', fraction: 0.5 }, 1000);
    expect(live).toEqual([{ ...base, fraction: 0.5, updatedAt: 1000 }]);
    expect(recent).toHaveLength(1);
  });
  it('says how long a run took when it finishes', () => {
    const { live } = upsert([base], [], { id: 'a', kind: 'progress', state: 'failed', fraction: null }, 42_000);
    expect(live[0]).toMatchObject({ state: 'failed', message: '42s' });
    expect(upsert([base], [], { id: 'a', kind: 'progress', state: 'done', fraction: null }, 125_000).live[0]?.message).toBe('2m 5s');
  });
  it('starts a new run when a finished one reports again', () => {
    const done = { ...base, state: 'done' as const, message: '3s' };
    const { live, recent } = upsert([done], [done], { id: 'a', kind: 'progress', state: 'running', fraction: null }, 9000);
    expect(live[0]).toMatchObject({ state: 'running', startedAt: 9000, title: 'Build', message: null });
    expect(recent).toHaveLength(2);
  });
  it('names an agent without a project after its tool', () => {
    expect(upsert([], [], { id: 'x', kind: 'agent', source: 'claude', state: 'running', fraction: null }, 0).live[0]?.title).toBe('Claude');
    expect(upsert([], [], { id: 'x', kind: 'agent', source: 'generic', state: 'running', fraction: null }, 0).live[0]?.title).toBe('Agent');
  });
  it('keeps the newest twenty', () => {
    let recent: Activity[] = [];
    for (let i = 0; i < 25; i++) recent = upsert([], recent, { id: `p${i}`, kind: 'progress', state: 'done', fraction: null }, i).recent;
    expect(recent).toHaveLength(20);
    expect(recent[0]?.id).toBe('p24');
  });
});

describe('topActivity', () => {
  it('puts waiting first, then results, then running, newest first', () => {
    const running = { ...base, id: 'r', updatedAt: 9 };
    const done = { ...base, id: 'd', state: 'done' as const, updatedAt: 1 };
    const waiting = { ...base, id: 'w', kind: 'agent' as const, state: 'waiting' as const, updatedAt: 0 };
    expect(topActivity([running, done, waiting])?.id).toBe('w');
    expect(topActivity([running, done])?.id).toBe('d');
    expect(topActivity([])).toBeNull();
  });
});

describe('expiresAt', () => {
  it('lets results linger briefly and running work much longer', () => {
    expect(expiresAt({ ...base, state: 'done' })).toBe(8000);
    expect(expiresAt(base)).toBe(10 * 60_000);
    expect(expiresAt({ ...base, kind: 'agent' })).toBe(2 * 60 * 60_000);
  });
});

describe('useActivity', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    useActivity.setState({ live: [], recent: [], banner: null });
  });
  afterEach(() => vi.useRealTimers());

  it('says once that an agent needs you, then lets it go when the session ends', () => {
    const { agent } = useActivity.getState();
    expect(agent('s', 'claude', 'working', 'visor', null)).toBe(false);
    expect(agent('s', 'claude', 'waiting', 'visor', 'Allow Bash?')).toBe(true);
    expect(useActivity.getState().banner).toMatchObject({ title: 'Claude needs you', subtitle: 'visor', attention: true });
    expect(agent('s', 'claude', 'waiting', 'visor', 'Allow Bash?')).toBe(false);
    agent('s', 'claude', 'end', null, null);
    expect(useActivity.getState().live).toEqual([]);
  });

  it('drops a repeated banner and clears after a few seconds', () => {
    const { notify } = useActivity.getState();
    expect(notify({ title: 'Hi', subtitle: null, style: 'info', attention: false })).toBe(true);
    expect(notify({ title: 'Hi', subtitle: null, style: 'info', attention: false })).toBe(false);
    vi.advanceTimersByTime(4000);
    expect(useActivity.getState().banner).toBeNull();
  });

  it('removes a finished build on its own', () => {
    useActivity.getState().progress('b', 'done', 'Build');
    expect(useActivity.getState().live).toHaveLength(1);
    vi.advanceTimersByTime(8001);
    expect(useActivity.getState().live).toHaveLength(0);
    expect(useActivity.getState().recent).toHaveLength(1);
  });
});
