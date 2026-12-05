export const programName = (path: string) => (path.split(/[\\/]/).pop() ?? path).replace(/\.exe$/i, '') || 'Unknown';

// Desktop apps that listen on a port for their own reasons, not something you started.
// ponytail: a name list; a "hide" per row if people keep finding more.
const DESKTOP_APPS = /^(spotify|steam|steamwebhelper|dropbox|onedrive|ms-teams|teams|slack|discord|zoom|nvcontainer|nvidia.*|razer.*|lghub.*|icue|adobe.*|creative cloud|googledrivefs|code|devenv|msedgewebview2|phoneexperiencehost)$/i;

/** Something you started to develop with: not part of Windows, not another user's, not a desktop app's own port. */
export function isDevServer(path: string) {
  if (!path) return false;
  if (/^[a-z]:\\windows\\/i.test(path)) return false;
  return !DESKTOP_APPS.test(programName(path));
}

// Apps that hold the mic for a call. A browser counts too: Meet and most web calls run in one.
const CALL_APPS = [/^zoom/, /teams/, /webex|ciscocollabhost/, /^slack/, /^discord/, /skype/, /whatsapp/, /^(chrome|msedge|firefox|brave|opera|arc|vivaldi)\.exe$/];
export const isCall = (apps: string[]) => apps.some((a) => CALL_APPS.some((p) => p.test(a)));
