import { describe, expect, it } from 'vitest';
import { MAX_TEXT, parseArgs, parseUrl } from './command';

describe('parseUrl', () => {
  it('reads each kind of link', () => {
    expect(parseUrl('visor://notify?title=Build%20done&style=success&sound')).toEqual({ kind: 'notify', title: 'Build done', subtitle: null, style: 'success', sound: true });
    expect(parseUrl('visor://progress?id=b&value=0.4&title=Build')).toEqual({ kind: 'progress', id: 'b', progress: 0.4, title: 'Build' });
    expect(parseUrl('visor://progress?id=b&value=7')).toMatchObject({ progress: 1 });
    expect(parseUrl('visor://agent?id=s1&event=waiting&source=claude&project=visor')).toEqual({ kind: 'agent', id: 's1', source: 'claude', event: 'waiting', project: 'visor', message: null });
    expect(parseUrl('visor://timer?minutes=25')).toEqual({ kind: 'timer', minutes: 25 });
    expect(parseUrl('visor://timer/cancel')).toEqual({ kind: 'timer', minutes: null });
    expect(parseUrl('visor://task?text=ship%20it')).toEqual({ kind: 'task', text: 'ship it' });
    expect(parseUrl('visor://open/shelf')).toEqual({ kind: 'open', tab: 'shelf' });
    expect(parseUrl('visor://settings/Music#edgeGlow')).toEqual({ kind: 'settings', pane: 'music', anchor: 'edgeGlow' });
  });
  it('turns away what it cannot use', () => {
    expect(parseUrl('https://notify?title=x')).toBeNull();
    expect(parseUrl('visor://notify')).toBeNull();
    expect(parseUrl('visor://progress?id=b&value=nope')).toBeNull();
    expect(parseUrl('visor://timer?minutes=0')).toBeNull();
    expect(parseUrl('visor://timer?minutes=601')).toBeNull();
    expect(parseUrl('visor://rm?path=C:/')).toBeNull();
    expect(parseUrl('not a link')).toBeNull();
  });
  it('caps text a web page could send', () => {
    const long = 'x'.repeat(1000);
    expect(parseUrl(`visor://notify?title=${long}`)).toMatchObject({ title: 'x'.repeat(MAX_TEXT) });
    expect(parseUrl(`visor://progress?id=${long}&value=1`)).toMatchObject({ id: 'x'.repeat(64) });
  });
});

describe('parseArgs', () => {
  it('reads the command line the way the Mac tool does', () => {
    expect(parseArgs(['notify', 'Tests', 'passed', '--style', 'success', '--sound'])).toEqual({ kind: 'notify', title: 'Tests passed', subtitle: null, style: 'success', sound: true });
    expect(parseArgs(['progress', 'busy', '--title', 'npm test'], 'C:\\code\\app')).toEqual({ kind: 'progress', id: 'app', progress: 'busy', title: 'npm test' });
    expect(parseArgs(['timer', '5'])).toEqual({ kind: 'timer', minutes: 5 });
    expect(parseArgs(['timer', 'cancel'])).toEqual({ kind: 'timer', minutes: null });
    expect(parseArgs(['task', 'call', 'the', 'bank'])).toEqual({ kind: 'task', text: 'call the bank' });
    expect(parseArgs(['open'])).toEqual({ kind: 'open', tab: 'home' });
    expect(parseArgs(['open', 'nowhere'])).toBeNull();
    expect(parseArgs(['visor://peek'])).toEqual({ kind: 'peek' });
    expect(parseArgs([])).toBeNull();
    expect(parseArgs(['notify', 'x', '--style', 'loud'])).toBeNull();
  });

  it('reads Claude Code hook JSON passed on from stdin', () => {
    const hook = (o: object) => parseArgs(['agent', 'claude', JSON.stringify(o)]);
    expect(hook({ hook_event_name: 'UserPromptSubmit', session_id: 'abc', cwd: 'C:\\code\\visor' })).toEqual({ kind: 'agent', id: 'abc', source: 'claude', event: 'working', project: 'visor', message: null });
    expect(hook({ hook_event_name: 'Notification', session_id: 'abc', message: 'Claude needs your permission to use Bash' })).toMatchObject({ event: 'waiting', message: 'Claude needs your permission to use Bash' });
    expect(hook({ hook_event_name: 'Notification', session_id: 'abc', notification_type: 'idle_prompt' })).toBeNull();
    expect(hook({ hook_event_name: 'Notification', session_id: 'abc', message: 'Claude is waiting for your input' })).toBeNull();
    expect(hook({ hook_event_name: 'Stop', session_id: 'abc' })).toMatchObject({ event: 'done' });
    expect(hook({ hook_event_name: 'SessionEnd', session_id: 'abc' })).toMatchObject({ event: 'end' });
    expect(hook({ hook_event_name: 'PreCompact', session_id: 'abc' })).toBeNull();
    expect(parseArgs(['agent', 'claude', 'not json'])).toBeNull();
  });

  it("reads Codex's notify argument as a finished turn", () => {
    const payload = JSON.stringify({ type: 'agent-turn-complete', 'thread-id': 't1', cwd: '/work/api', 'last-assistant-message': 'All tests pass.' });
    expect(parseArgs(['agent', 'codex', payload])).toEqual({ kind: 'agent', id: 't1', source: 'codex', event: 'done', project: 'api', message: 'All tests pass.' });
  });

  it('keys a generic agent by its folder when it gives no id', () => {
    expect(parseArgs(['agent', 'generic', 'working'], 'D:\\repos\\site')).toEqual({ kind: 'agent', id: 'generic:site', source: 'generic', event: 'working', project: 'site', message: null });
    expect(parseArgs(['agent', 'generic'])).toBeNull();
  });
});
