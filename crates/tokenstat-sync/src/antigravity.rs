// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
//
//! Antigravity (Google) sync.
//!
//! Everything here is local. tokenstat holds no Antigravity credential and
//! makes no request to Google.
//!
//! 1. **CLI conversations** (`~/.gemini/antigravity-cli/conversations/*.db`) are
//!    parsed offline by `tokenstat-core` (protobuf `gen_metadata`).
//! 2. **IDE sessions** need a running language server. This crate discovers it
//!    on loopback, pulls generator metadata over Connect-RPC, and writes JSONL
//!    under the tokenstat data dir for core to ingest.
//! 3. **Plan limits** come from the running language server, or else from
//!    `agy usage --json` (falling back to `agy -p /usage --output-format json`
//!    on older builds), the same groups the interactive `/usage` command shows.
//!    agy holds the login, tokenstat only parses the answer.

use std::fs;
use std::time::Duration;

use serde_json::Value;
use tokenstat_core::Store;
use tokenstat_core::limits::ProviderLimits;
use tokenstat_core::sources::antigravity_cache;

use crate::FetchReport;
use crate::antigravity_ide;

const CLI_USAGE_TIMEOUT: Duration = Duration::from_secs(20);
const CLI_LEGACY_TIMEOUT: Duration = Duration::from_secs(45);

/// Plan limits for Home: running IDE first, then `agy /usage`.
///
/// The language server needs no credential from us. The CLI path lets agy
/// use its own login and returns the same group windows `/usage` shows.
pub fn limits() -> ProviderLimits {
    let ide = antigravity_ide::limits();
    if ide.has_reading() {
        return ide;
    }
    cli_usage().unwrap_or(ide)
}

const MODELS_RETRY: Duration = Duration::from_secs(10 * 60);

#[derive(Default)]
struct ModelsGate {
    retry_at: Option<std::time::Instant>,
    activity: Option<std::time::SystemTime>,
}

fn models_gate() -> std::sync::MutexGuard<'static, ModelsGate> {
    static GATE: std::sync::OnceLock<std::sync::Mutex<ModelsGate>> = std::sync::OnceLock::new();
    GATE.get_or_init(Default::default)
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner)
}

fn agy_activity() -> Option<std::time::SystemTime> {
    let home = directories::BaseDirs::new()?;
    let conversations = home
        .home_dir()
        .join(".gemini")
        .join("antigravity-cli")
        .join("conversations");
    fs::metadata(conversations)
        .and_then(|meta| meta.modified())
        .ok()
}

pub fn models_ready(force: bool) -> bool {
    let gate = models_gate();
    match gate.retry_at {
        None => true,
        Some(_) if force => true,
        Some(at) if std::time::Instant::now() >= at => true,
        Some(_) => agy_activity() != gate.activity,
    }
}

pub fn models_finished(ok: bool) {
    let mut gate = models_gate();
    if ok {
        *gate = ModelsGate::default();
    } else {
        gate.retry_at = Some(std::time::Instant::now() + MODELS_RETRY);
        gate.activity = agy_activity();
    }
}

fn cli_usage() -> Option<ProviderLimits> {
    let program = crate::vendor_cli::program("agy", AGY_DIRS)?;
    for (args, timeout) in [
        (["usage", "--json"].as_slice(), CLI_USAGE_TIMEOUT),
        (
            [
                "-p",
                "/usage",
                "--output-format",
                "json",
                "--print-timeout",
                "30s",
            ]
            .as_slice(),
            CLI_LEGACY_TIMEOUT,
        ),
    ] {
        let Some(raw) = crate::vendor_cli::run(&program, args, AGY_DIRS, timeout) else {
            continue;
        };
        let Ok(value) = serde_json::from_str::<Value>(raw.trim()) else {
            continue;
        };
        if let Some(reading) = cli_usage_reading(&value) {
            return Some(reading);
        }
    }
    None
}

/// Where agy's Windows installer puts it, beside the shared defaults.
#[cfg(windows)]
const AGY_DIRS: &[&str] = &["AppData/Local/Programs/agy"];
#[cfg(not(windows))]
const AGY_DIRS: &[&str] = &[];

fn cli_usage_reading(value: &Value) -> Option<ProviderLimits> {
    if let Some(status) = value.get("status").and_then(Value::as_str)
        && status != "SUCCESS"
    {
        return None;
    }
    let data = if let Some(command) = value.get("command") {
        if command.get("name").and_then(Value::as_str) != Some("usage") {
            return None;
        }
        command.get("data").unwrap_or(command)
    } else if value.get("groups").is_some() {
        value
    } else {
        return None;
    };
    let windows = antigravity_ide::quota_summary_windows(data);
    if windows.is_empty() {
        return None;
    }
    Some(ProviderLimits {
        profile_id: None,
        source: "antigravity".into(),
        plan: None,
        windows,
        observed_at_ms: jiff::Timestamp::now().as_millisecond(),
        note: None,
        stale: false,
    })
}

/// Sync the IDE session cache (when the app is open) and ingest cached events.
pub fn fetch_into(
    store: &mut Store,
    tz: &jiff::tz::TimeZone,
    force: bool,
) -> anyhow::Result<FetchReport> {
    let mut parts: Vec<String> = Vec::new();
    let mut from_cache = false;
    let mut failed = false;

    match antigravity_ide::sync_sessions(force) {
        Ok(ide) => {
            from_cache = ide.from_cache;
            parts.push(ide.message);
        }
        Err(e) => {
            failed = true;
            parts.push(format!("IDE sync failed: {e}"));
        }
    }

    let events = ingest_ide_cache(store, tz)?;
    if events > 0 {
        parts.push(format!("{events} IDE usage events"));
    }

    Ok(FetchReport {
        vendor: "antigravity",
        events,
        from_cache,
        skipped_no_token: false,
        failed,
        message: Some(parts.join(" · ")),
    })
}

fn ingest_ide_cache(store: &mut Store, tz: &jiff::tz::TimeZone) -> anyhow::Result<usize> {
    let Some(root) = antigravity_cache::discover() else {
        return Ok(0);
    };
    let mut events = Vec::new();
    for path in antigravity_cache::shards(&root) {
        let Ok(text) = fs::read_to_string(&path) else {
            continue;
        };
        let parsed = antigravity_cache::parse_file(&path, &text);
        events.extend(parsed.events);
    }
    if events.is_empty() {
        return Ok(0);
    }
    let n = events.len();
    store.insert_events(&events, tz)?;
    Ok(n)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_failed_run_waits_until_refresh_or_the_retry_time() {
        models_finished(true);
        assert!(models_ready(false));
        models_finished(false);
        assert!(!models_ready(false));
        assert!(models_ready(true));
        let retry = models_gate().retry_at.expect("waits");
        assert!(retry <= std::time::Instant::now() + MODELS_RETRY);
        models_finished(true);
        assert!(models_ready(false));
    }

    #[test]
    fn bare_summary_body_maps_like_the_ide_envelope() {
        let bare = serde_json::json!({"groups": [
            {"displayName": "Gemini Models", "buckets": [
                {"window": "weekly", "remainingFraction": 0.5, "resetTime": "2026-11-30T01:00:00Z"},
                {"window": "5h", "remainingFraction": 0.97, "resetTime": "2026-11-25T23:30:00Z"}
            ]}
        ]});
        let windows = antigravity_ide::quota_summary_windows(&bare);
        assert_eq!(windows.len(), 2);
        assert_eq!(windows[0].label, "Gemini Models · weekly");
        assert_eq!(windows[0].percent, 50.0);
        assert_eq!(windows[1].label, "Gemini Models · 5-hour");
        assert!((windows[1].percent - 3.0).abs() < 1e-9);
    }

    #[test]
    fn agy_usage_json_maps_group_windows() {
        let raw = serde_json::json!({
            "status": "SUCCESS",
            "command": {
                "name": "usage",
                "data": {
                    "groups": [{
                        "name": "Gemini Models",
                        "buckets": [
                            {"window": "weekly", "remaining_fraction": 0.5, "reset_time": "2026-11-30T01:00:00Z"},
                            {"window": "5h", "remaining_fraction": 0.97, "reset_time": "2026-11-25T23:30:00Z"}
                        ]
                    }, {
                        "name": "Claude and GPT models",
                        "buckets": [
                            {"window": "weekly", "remaining_fraction": 1.0, "reset_time": "1970-01-01T00:00:00Z"}
                        ]
                    }]
                }
            }
        });
        let limits = cli_usage_reading(&raw).unwrap();
        assert_eq!(limits.windows.len(), 3);
        assert_eq!(limits.windows[0].label, "Gemini Models · weekly");
        assert_eq!(limits.windows[0].percent, 50.0);
        assert_eq!(limits.windows[1].label, "Gemini Models · 5-hour");
        assert!((limits.windows[1].percent - 3.0).abs() < 1e-9);
        assert_eq!(limits.windows[2].label, "Claude and GPT models · weekly");
        assert_eq!(limits.windows[2].percent, 0.0);
        assert_eq!(limits.windows[2].resets_at_ms, None);

        let bare = serde_json::json!({
            "groups": [{
                "name": "Gemini Models",
                "buckets": [{"window": "weekly", "remaining_fraction": 0.75, "reset_time": "2026-12-14T17:43:11Z"}]
            }]
        });
        let bare_limits = cli_usage_reading(&bare).unwrap();
        assert_eq!(bare_limits.windows.len(), 1);
        assert_eq!(bare_limits.windows[0].percent, 25.0);

        let error =
            serde_json::json!({"status": "ERROR", "command": {"name": "usage", "data": bare}});
        assert!(cli_usage_reading(&error).is_none());
    }

    #[test]
    #[ignore = "requires an installed, signed-in agy or Antigravity app"]
    fn installed_agy_or_ide_limits_report_windows() {
        let limits = limits();
        eprintln!(
            "plan={:?} note={:?} windows={}",
            limits.plan,
            limits.note,
            limits.windows.len()
        );
        for window in &limits.windows {
            eprintln!(
                "  {} {:.1}% resets={:?}",
                window.label, window.percent, window.resets_at_ms
            );
        }
        assert!(limits.has_reading(), "{:?}", limits.note);
    }
}
