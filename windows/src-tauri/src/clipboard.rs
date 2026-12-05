use crate::error::{Error, Result};
use std::sync::atomic::{AtomicBool, Ordering};
use windows::{
    core::w,
    Win32::{
        Foundation::{GlobalFree, HANDLE, HGLOBAL},
        System::{
            DataExchange::{
                CloseClipboard, EmptyClipboard, GetClipboardData, IsClipboardFormatAvailable,
                OpenClipboard, RegisterClipboardFormatW, SetClipboardData,
            },
            Memory::{GlobalAlloc, GlobalLock, GlobalSize, GlobalUnlock, GMEM_MOVEABLE},
        },
    },
};

/// CF_UNICODETEXT, without pulling in the Ole feature for one constant.
const CF_UNICODETEXT: u32 = 13;
/// Settings › Shelf's clipboard history, off until turned on: nothing is read before then.
pub static HISTORY: AtomicBool = AtomicBool::new(false);
/// Visor's own copy, which the history would otherwise hand straight back.
static OWN_COPY: AtomicBool = AtomicBool::new(false);
/// Longer than this is a log or a file's worth, not something to pick from a shelf.
const MAX_CHARS: usize = 20_000;

/// Win32's clipboard rather than WinRT's: it works from any thread and needs no focused window,
/// and the island never takes focus.
pub fn set_text(text: &str) -> Result<()> {
    let wide: Vec<u16> = text.encode_utf16().chain(Some(0)).collect();
    unsafe {
        OpenClipboard(None).map_err(|e| Error(format!("The clipboard is busy: {e}")))?;
        let result = (|| {
            EmptyClipboard()?;
            let memory = GlobalAlloc(GMEM_MOVEABLE, wide.len() * 2)?;
            let target = GlobalLock(memory).cast::<u16>();
            if target.is_null() {
                let _ = GlobalFree(Some(memory));
                return Err(windows::core::Error::from_thread());
            }
            std::ptr::copy_nonoverlapping(wide.as_ptr(), target, wide.len());
            let _ = GlobalUnlock(memory);
            OWN_COPY.store(true, Ordering::Relaxed);
            // Once set, the clipboard owns the memory; it's freed here only if that fails.
            if let Err(e) = SetClipboardData(CF_UNICODETEXT, Some(HANDLE(memory.0))) {
                let _ = GlobalFree(Some(memory));
                return Err(e);
            }
            Ok(())
        })();
        let _ = CloseClipboard();
        result.map_err(Error::from)
    }
}

/// The shelf's Copy, for text and links.
#[tauri::command]
pub fn copy_to_clipboard(text: String) -> Result<()> {
    set_text(&text)
}

/// The text just copied, for the shelf's history; None when the history is off, the copy is
/// Visor's own, or the app that copied it asked to be left out, as password managers do.
pub fn copied() -> Option<String> {
    if !HISTORY.load(Ordering::Relaxed) || OWN_COPY.swap(false, Ordering::Relaxed) {
        return None;
    }
    unsafe {
        // The formats Windows' own clipboard history honours.
        let exclude = RegisterClipboardFormatW(w!("ExcludeClipboardContentFromMonitorProcessing"));
        let history = RegisterClipboardFormatW(w!("CanIncludeInClipboardHistory"));
        if IsClipboardFormatAvailable(exclude).is_ok()
            || IsClipboardFormatAvailable(CF_UNICODETEXT).is_err()
        {
            return None;
        }
        if let Err(e) = OpenClipboard(None) {
            eprintln!("visor: the clipboard is busy: {e}");
            return None;
        }
        let read = |format: u32| -> Option<(HGLOBAL, *const u8, usize)> {
            let memory = HGLOBAL(GetClipboardData(format).ok()?.0);
            let at = GlobalLock(memory).cast::<u8>().cast_const();
            (!at.is_null()).then(|| (memory, at, GlobalSize(memory)))
        };
        let mut allowed = true;
        if IsClipboardFormatAvailable(history).is_ok() {
            if let Some((memory, at, size)) = read(history) {
                allowed = size < 4 || at.cast::<u32>().read_unaligned() != 0;
                let _ = GlobalUnlock(memory);
            }
        }
        let text =
            allowed
                .then(|| read(CF_UNICODETEXT))
                .flatten()
                .and_then(|(memory, at, size)| {
                    let units = std::slice::from_raw_parts(at.cast::<u16>(), size / 2);
                    let end = units.iter().position(|&u| u == 0).unwrap_or(units.len());
                    let text = (end <= MAX_CHARS).then(|| String::from_utf16_lossy(&units[..end]));
                    let _ = GlobalUnlock(memory);
                    text
                });
        let _ = CloseClipboard();
        text.filter(|t| !t.trim().is_empty())
    }
}
