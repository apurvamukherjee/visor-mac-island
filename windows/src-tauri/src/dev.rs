//! The developer side: the `visor` command, `visor://` links, agent config files and local servers.
//! Rust only reads and writes here; the frontend decides what goes in (src/settings/connectors.ts).

use crate::error::{Error, Result};
use std::{fs, path::PathBuf};
use windows::Win32::{
    Foundation::{CloseHandle, ERROR_INSUFFICIENT_BUFFER, WIN32_ERROR},
    NetworkManagement::IpHelper::{
        GetExtendedTcpTable, MIB_TCP6TABLE_OWNER_PID, MIB_TCPTABLE_OWNER_PID,
        TCP_TABLE_OWNER_PID_LISTENER,
    },
    Networking::WinSock::{AF_INET, AF_INET6},
    System::Threading::{
        OpenProcess, QueryFullProcessImageNameW, TerminateProcess, PROCESS_NAME_WIN32,
        PROCESS_QUERY_LIMITED_INFORMATION, PROCESS_TERMINATE,
    },
};
use windows_registry::CURRENT_USER;

fn exe() -> Result<String> {
    Ok(std::env::current_exe()?.display().to_string())
}

/// Lets a link like visor://timer?minutes=5 reach Visor, from a browser, Stream Deck or a script.
/// Rewritten at each start, so it follows Visor when it moves.
pub fn register_scheme() -> Result<()> {
    let key = CURRENT_USER.create(r"Software\Classes\visor")?;
    key.set_string("", "URL:Visor")?;
    key.set_string("URL Protocol", "")?;
    CURRENT_USER
        .create(r"Software\Classes\visor\shell\open\command")?
        .set_string("", format!("\"{}\" \"%1\"", exe()?))?;
    Ok(())
}

/// Already on every user's PATH, so the command works in a new terminal with nothing else to set up.
fn cli_path() -> Result<PathBuf> {
    let local =
        std::env::var_os("LOCALAPPDATA").ok_or_else(|| Error("LOCALAPPDATA is not set".into()))?;
    Ok(PathBuf::from(local).join(r"Microsoft\WindowsApps\visor.cmd"))
}

/// The `visor` command: hands its arguments to Visor.exe, except `run`, which only a shell can do,
/// since Visor.exe is gone before the command it would watch has started.
fn script(exe: &str) -> String {
    format!(
        r#"@echo off
setlocal
set "VISOR={exe}"
if /i not "%~1"=="run" (
  "%VISOR%" %*
  exit /b %errorlevel%
)
set "line="
:next
shift
if "%~1"=="" goto go
if not defined line if "%~1"=="--" goto next
set line=%line% %1
goto next
:go
if not defined line (
  echo visor: put the command after --, e.g. visor run -- npm test
  exit /b 64
)
set "line=%line:~1%"
set "title=%line:"=%"
set "id=run-%random%"
"%VISOR%" progress busy --id %id% --title "%title%"
call %line%
set "rc=%errorlevel%"
if "%rc%"=="0" (
  "%VISOR%" progress done --id %id%
) else (
  "%VISOR%" progress failed --id %id%
  "%VISOR%" notify "Failed: %title%" --subtitle "exit %rc%" --style error
)
exit /b %rc%
"#
    )
    .replace('\n', "\r\n")
}

#[tauri::command]
pub fn cli_status() -> Result<Option<String>> {
    let path = cli_path()?;
    Ok(path.exists().then(|| path.display().to_string()))
}

#[tauri::command]
pub fn cli_install() -> Result<String> {
    let path = cli_path()?;
    fs::write(&path, script(&exe()?))?;
    register_scheme()?;
    Ok(path.display().to_string())
}

#[tauri::command]
pub fn cli_remove() -> Result<()> {
    Ok(fs::remove_file(cli_path()?)?)
}

/// For an agent's hook: Visor.exe itself, so the hook needs no shell and no PATH.
#[tauri::command]
pub fn exe_path() -> Result<String> {
    exe()
}

/// Only these two files, so the frontend can't be talked into writing anywhere else.
fn agent_file(which: &str) -> Result<PathBuf> {
    let home =
        std::env::var_os("USERPROFILE").ok_or_else(|| Error("USERPROFILE is not set".into()))?;
    let home = PathBuf::from(home);
    match which {
        "claude" => Ok(home.join(r".claude\settings.json")),
        "codex" => Ok(home.join(r".codex\config.toml")),
        _ => Err(Error(format!("{which} is not an agent Visor connects to"))),
    }
}

/// The file's text, or None when the agent has no config yet.
#[tauri::command]
pub fn read_agent_file(which: String) -> Result<Option<String>> {
    let path = agent_file(&which)?;
    match fs::read_to_string(&path) {
        Ok(text) => Ok(Some(text)),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(e.into()),
    }
}

/// Keeps the file as it was beside it, once, before Visor first changes it.
#[tauri::command]
pub fn write_agent_file(which: String, text: String) -> Result<()> {
    let path = agent_file(&which)?;
    if let Some(dir) = path.parent() {
        fs::create_dir_all(dir)?;
    }
    let backup = path.with_extension(format!(
        "{}.visor-backup",
        path.extension()
            .and_then(|e| e.to_str())
            .unwrap_or_default()
    ));
    if path.exists() && !backup.exists() {
        fs::copy(&path, &backup)?;
    }
    Ok(fs::write(path, text)?)
}

#[derive(serde::Serialize)]
pub struct Port {
    port: u16,
    pid: u32,
    /// The program's full path; empty when Windows won't say (another user's or a protected process).
    path: String,
}

/// GetExtendedTcpTable's two-call dance: ask for the size, then for the table.
fn table(family: u16) -> Result<Vec<u8>> {
    let mut size = 0u32;
    let mut buffer = Vec::<u8>::new();
    loop {
        let code = unsafe {
            GetExtendedTcpTable(
                Some(buffer.as_mut_ptr().cast()),
                &mut size,
                false,
                family as u32,
                TCP_TABLE_OWNER_PID_LISTENER,
                0,
            )
        };
        match WIN32_ERROR(code) {
            WIN32_ERROR(0) => return Ok(buffer),
            ERROR_INSUFFICIENT_BUFFER => buffer.resize(size as usize, 0),
            e => return Err(windows::core::Error::from(e.to_hresult()).into()),
        }
    }
}

fn process_path(pid: u32) -> String {
    unsafe {
        let Ok(process) = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid) else {
            return String::new();
        };
        let mut name = [0u16; 1024];
        let mut len = name.len() as u32;
        let read = QueryFullProcessImageNameW(
            process,
            PROCESS_NAME_WIN32,
            windows::core::PWSTR(name.as_mut_ptr()),
            &mut len,
        );
        let _ = CloseHandle(process);
        if read.is_err() {
            return String::new();
        }
        String::from_utf16_lossy(&name[..len as usize])
    }
}

/// Every TCP port something listens on, IPv4 and IPv6, once per program and port.
#[tauri::command]
pub async fn ports() -> Result<Vec<Port>> {
    let mut seen = Vec::<(u16, u32)>::new();
    let v4 = table(AF_INET.0)?;
    let v6 = table(AF_INET6.0)?;
    unsafe {
        if !v4.is_empty() {
            let t = &*(v4.as_ptr() as *const MIB_TCPTABLE_OWNER_PID);
            let rows = std::slice::from_raw_parts(t.table.as_ptr(), t.dwNumEntries as usize);
            seen.extend(
                rows.iter()
                    .map(|r| (u16::from_be(r.dwLocalPort as u16), r.dwOwningPid)),
            );
        }
        if !v6.is_empty() {
            let t = &*(v6.as_ptr() as *const MIB_TCP6TABLE_OWNER_PID);
            let rows = std::slice::from_raw_parts(t.table.as_ptr(), t.dwNumEntries as usize);
            seen.extend(
                rows.iter()
                    .map(|r| (u16::from_be(r.dwLocalPort as u16), r.dwOwningPid)),
            );
        }
    }
    seen.sort_unstable();
    seen.dedup();
    Ok(seen
        .into_iter()
        .map(|(port, pid)| Port {
            port,
            pid,
            path: process_path(pid),
        })
        .collect())
}

/// Ends the program behind a port. Only the Dev tab's press-and-hold asks for this; no link can.
#[tauri::command]
pub fn stop_process(pid: u32) -> Result<()> {
    unsafe {
        let process = OpenProcess(PROCESS_TERMINATE, false, pid)?;
        let done = TerminateProcess(process, 1);
        let _ = CloseHandle(process);
        Ok(done?)
    }
}
