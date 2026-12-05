use crate::{audio, clipboard, error::Result, state};
use std::{
    sync::{
        atomic::{AtomicBool, Ordering},
        mpsc::{self, Sender},
        OnceLock,
    },
    thread,
};
use tauri::{AppHandle, Emitter, Manager};
use windows::{
    core::w,
    Win32::{
        Foundation::{HWND, LPARAM, LRESULT, WPARAM},
        System::{
            DataExchange::{AddClipboardFormatListener, COPYDATASTRUCT},
            LibraryLoader::GetModuleHandleW,
            RemoteDesktop::{WTSRegisterSessionNotification, NOTIFY_FOR_THIS_SESSION},
        },
        UI::{
            Input::KeyboardAndMouse::{
                RegisterHotKey, MOD_ALT, MOD_CONTROL, MOD_NOREPEAT, VIRTUAL_KEY, VK_SPACE, VK_T,
                VK_VOLUME_DOWN, VK_VOLUME_MUTE, VK_VOLUME_UP,
            },
            WindowsAndMessaging::{
                CallNextHookEx, CreateWindowExW, DefWindowProcW, DispatchMessageW, GetMessageW,
                RegisterClassW, SetWindowsHookExW, HWND_MESSAGE, KBDLLHOOKSTRUCT, MSG,
                WH_KEYBOARD_LL, WINDOW_EX_STYLE, WINDOW_STYLE, WM_APP, WM_CLIPBOARDUPDATE,
                WM_COPYDATA, WM_HOTKEY, WM_KEYDOWN, WM_SYSKEYDOWN, WM_WTSSESSION_CHANGE, WNDCLASSW,
                WTS_SESSION_LOCK, WTS_SESSION_UNLOCK,
            },
        },
    },
};

/// The Settings switch "Volume and brightness in the island", off until the frontend says, as on the Mac.
pub static REPLACE_HUD: AtomicBool = AtomicBool::new(false);
static APP: OnceLock<AppHandle> = OnceLock::new();
/// Volume keys on their way to the thread that acts on them.
static PRESSES: OnceLock<Sender<VIRTUAL_KEY>> = OnceLock::new();
/// Windows' own step for the volume keys.
const STEP: f32 = 0.02;
const OPEN_HOTKEY: i32 = 1;
const CAPTURE_HOTKEY: i32 = 2;
/// The message-only window's class, which a second launch looks up to reach this one.
pub const SESSION_CLASS: windows::core::PCWSTR = w!("VisorSession");
/// Sent by a second launch: open Settings here, since a tray app that's already running
/// otherwise looks like it ignored the click on its Start menu tile.
pub const WM_SHOW_SETTINGS: u32 = WM_APP + 1;
/// A WM_COPYDATA from a second launch carrying a command: the caller's folder, then its arguments,
/// split by U+001F, which no argument holds.
pub const COMMAND_DATA: usize = 0x5649_534F;
pub const SEPARATOR: char = '\u{1f}';

/// Hook and session window both need a message loop on the thread that made them, so they share this one.
pub fn run(app: AppHandle) {
    APP.get_or_init(|| app);
    let (send, presses) = mpsc::channel();
    PRESSES.get_or_init(|| send);
    // Windows quietly unhooks a low-level hook that's slow to answer, and then the keys go back to
    // its own flyout until a restart. Audio calls can stall while a Bluetooth device switches, so
    // the hook only queues the key and this thread does the work.
    thread::spawn(move || {
        audio::com();
        for vk in presses {
            if let Err(e) = press(vk) {
                eprintln!("visor: volume key failed: {e}");
            }
        }
    });
    if let Err(e) = install() {
        return eprintln!("visor: media keys and lock watch unavailable: {e}");
    }
    // Ctrl+Alt+Space opens the island under the pointer, for when reaching the top edge is a trek.
    // Another app may hold the combination already; then there is simply no shortcut.
    if let Err(e) = unsafe {
        RegisterHotKey(
            None,
            OPEN_HOTKEY,
            MOD_CONTROL | MOD_ALT | MOD_NOREPEAT,
            VK_SPACE.0 as u32,
        )
    } {
        eprintln!("visor: Ctrl+Alt+Space is taken: {e}");
    }
    // Ctrl+Alt+T, the Mac's Capture a Task: the Tasks window, typing into a new task.
    if let Err(e) = unsafe {
        RegisterHotKey(
            None,
            CAPTURE_HOTKEY,
            MOD_CONTROL | MOD_ALT | MOD_NOREPEAT,
            VK_T.0 as u32,
        )
    } {
        eprintln!("visor: Ctrl+Alt+T is taken: {e}");
    }
    let mut msg = MSG::default();
    while unsafe { GetMessageW(&mut msg, None, 0, 0) }.as_bool() {
        // A thread hotkey arrives here, not at a window procedure.
        if msg.message == WM_HOTKEY && msg.wParam.0 == OPEN_HOTKEY as usize {
            if let Some(Err(e)) = APP.get().map(toggle_island) {
                eprintln!("visor: opening the island failed: {e}");
            }
        }
        if msg.message == WM_HOTKEY && msg.wParam.0 == CAPTURE_HOTKEY as usize {
            if let Some(app) = APP.get().cloned() {
                // Off this thread, as with a second launch's Settings: see on_message.
                thread::spawn(move || {
                    if let Err(e) = crate::open_tasks(&app) {
                        eprintln!("visor: opening tasks failed: {e}");
                    }
                });
            }
        }
        // Posted messages (a second launch's) only reach the window procedure through here;
        // the session changes are sent, and arrive either way.
        unsafe { DispatchMessageW(&msg) };
    }
}

/// Tells the island on the pointer's monitor to open, or close if it's open.
fn toggle_island(app: &AppHandle) -> Result<()> {
    let cursor = app.cursor_position()?;
    for (label, window) in app.webview_windows() {
        let Some(monitor) = window.current_monitor()? else {
            continue;
        };
        let (at, size) = (monitor.position(), monitor.size());
        let inside = cursor.x >= at.x as f64
            && cursor.x < at.x as f64 + size.width as f64
            && cursor.y >= at.y as f64
            && cursor.y < at.y as f64 + size.height as f64;
        if label.starts_with("island-") && inside {
            return Ok(app.emit_to(label.as_str(), "toggle-island", ())?);
        }
    }
    Ok(())
}

fn install() -> Result<()> {
    unsafe {
        let module = GetModuleHandleW(None)?;
        SetWindowsHookExW(WH_KEYBOARD_LL, Some(on_key), Some(module.into()), 0)?;

        // A message-only window, just to be told when the session locks and unlocks.
        let class = WNDCLASSW {
            lpfnWndProc: Some(on_message),
            hInstance: module.into(),
            lpszClassName: SESSION_CLASS,
            ..Default::default()
        };
        RegisterClassW(&class);
        let window = CreateWindowExW(
            WINDOW_EX_STYLE(0),
            SESSION_CLASS,
            None,
            WINDOW_STYLE(0),
            0,
            0,
            0,
            0,
            Some(HWND_MESSAGE),
            None,
            Some(module.into()),
            None,
        )?;
        WTSRegisterSessionNotification(window, NOTIFY_FOR_THIS_SESSION)?;
        // Told of each copy rather than polling; nothing is read unless clipboard history is on.
        AddClipboardFormatListener(window)?;
    }
    Ok(())
}

unsafe extern "system" fn on_message(
    window: HWND,
    msg: u32,
    wparam: WPARAM,
    lparam: LPARAM,
) -> LRESULT {
    if msg == WM_SHOW_SETTINGS {
        // Off this thread: building a window waits on the main thread, and this one has to keep
        // answering the keyboard hook meanwhile or Windows unhooks it.
        if let Some(app) = APP.get().cloned() {
            thread::spawn(move || {
                if let Err(e) = crate::open_settings(&app) {
                    eprintln!("visor: opening settings for a second launch failed: {e}");
                }
            });
        }
        return LRESULT(0);
    }
    if msg == WM_COPYDATA {
        let data = unsafe { &*(lparam.0 as *const COPYDATASTRUCT) };
        if data.dwData == COMMAND_DATA && !data.lpData.is_null() {
            let units = unsafe {
                std::slice::from_raw_parts(data.lpData.cast::<u16>(), data.cbData as usize / 2)
            };
            if let Some(app) = APP.get() {
                deliver(app, &String::from_utf16_lossy(units));
            }
            return LRESULT(1);
        }
    }
    if msg == WM_CLIPBOARDUPDATE {
        if let (Some(app), Some(text)) = (APP.get(), clipboard::copied()) {
            if let Err(e) = app.emit("clipboard", text) {
                eprintln!("visor: sending a copy to the shelf failed: {e}");
            }
        }
        return LRESULT(0);
    }
    if msg == WM_WTSSESSION_CHANGE {
        if let Some(app) = APP.get() {
            match wparam.0 as u32 {
                WTS_SESSION_LOCK => state::update(app, |s| s.locked = true),
                WTS_SESSION_UNLOCK => state::update(app, |s| s.locked = false),
                _ => {}
            }
        }
    }
    unsafe { DefWindowProcW(window, msg, wparam, lparam) }
}

#[derive(serde::Serialize, Clone)]
struct Command<'a> {
    cwd: &'a str,
    args: Vec<&'a str>,
}

/// Hands a command to every island; each shows it, and the first monitor's acts on it (src/island/commands.ts).
pub fn deliver(app: &AppHandle, payload: &str) {
    let mut parts = payload.split(SEPARATOR);
    let cwd = parts.next().unwrap_or_default();
    let command = Command {
        cwd,
        args: parts.collect(),
    };
    if let Err(e) = app.emit("visor-command", command) {
        eprintln!("visor: passing on a command failed: {e}");
    }
}

/// Takes the volume keys from Windows, so its flyout stays away and the island shows instead.
unsafe extern "system" fn on_key(code: i32, wparam: WPARAM, lparam: LPARAM) -> LRESULT {
    if code >= 0 && REPLACE_HUD.load(Ordering::Relaxed) {
        let key = unsafe { &*(lparam.0 as *const KBDLLHOOKSTRUCT) };
        let vk = VIRTUAL_KEY(key.vkCode as u16);
        if matches!(vk, VK_VOLUME_UP | VK_VOLUME_DOWN | VK_VOLUME_MUTE) {
            if matches!(wparam.0 as u32, WM_KEYDOWN | WM_SYSKEYDOWN) {
                if let Some(Err(e)) = PRESSES.get().map(|p| p.send(vk)) {
                    eprintln!("visor: volume key lost: {e}");
                }
            }
            return LRESULT(1);
        }
    }
    unsafe { CallNextHookEx(None, code, wparam, lparam) }
}

fn press(vk: VIRTUAL_KEY) -> Result<()> {
    let v = audio::endpoint_volume()?;
    unsafe {
        if vk == VK_VOLUME_MUTE {
            v.SetMute(!v.GetMute()?.as_bool(), std::ptr::null())?;
        } else {
            let by = if vk == VK_VOLUME_UP { STEP } else { -STEP };
            let level = ((v.GetMasterVolumeLevelScalar()? + by) / STEP).round() * STEP;
            v.SetMasterVolumeLevelScalar(level.clamp(0.0, 1.0), std::ptr::null())?;
            v.SetMute(false, std::ptr::null())?;
        }
    }
    // At 0 or 100% the level doesn't change, but the HUD should still answer the key.
    if let Some(app) = APP.get() {
        app.emit("volume-key", ())?;
    }
    Ok(())
}
