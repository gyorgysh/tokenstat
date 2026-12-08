// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
//
// Source-available: source sharing and own builds are permitted.
// Store and commercial distribution of builds is reserved. See LICENSE.
// "tokenstat" and the tokenstat marks are trademarks of pueev OU and are not
// licensed with the code. See TRADEMARK.md.

//! What Grok's own account says is left of the plan.
//!
//! Unified Grok Build 2.0 exposes `grok usage --json`, which is tried first so
//! tokenstat relies on the CLI's own auth and refresh flow. When `grok usage`
//! is unavailable (older CLI builds or missing binary), tokenstat falls back to
//! the stored account in `~/.grok/auth.json` (Cursor-backed `cursor::session`
//! or legacy xAI OIDC) without rotating refresh tokens.

use std::path::{Path, PathBuf};
use std::time::Duration;

use serde::Deserialize;
use tokenstat_core::limits::{LimitSeverity, ProviderLimits, UsageWindow};

use crate::cursor::{LimitsFailure, LimitsReading};

const BILLING_URL: &str = "https://cli-chat-proxy.grok.com/v1/billing";
const TOKEN_AUTH: &str = "xai-grok-cli";
const GROK_DIRS: &[&str] = &[".grok/bin"];
const CLI_TIMEOUT: Duration = Duration::from_secs(25);

#[derive(Debug, Deserialize)]
struct StoredAccounts(std::collections::BTreeMap<String, StoredAccount>);

#[derive(Debug, Deserialize)]
struct StoredAccount {
    key: String,
    #[serde(default)]
    expires_at: Option<String>,
    #[serde(default)]
    create_time: Option<String>,
    #[serde(default)]
    oidc_issuer: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum AccountKind {
    Cursor,
    Xai,
}

#[derive(Debug, Clone)]
struct AccountCandidate {
    kind: AccountKind,
    key: String,
    expires_at_ms: Option<i64>,
    created_at_ms: Option<i64>,
}

#[derive(Debug, Deserialize)]
struct BillingResponse {
    #[serde(default)]
    config: Option<BillingConfig>,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct BillingConfig {
    #[serde(default)]
    monthly_limit: Option<Credits>,
    #[serde(default)]
    used: Option<Credits>,
    #[serde(default)]
    credit_usage_percent: Option<f64>,
    #[serde(default)]
    current_period: Option<Period>,
    #[serde(default)]
    billing_period_end: Option<String>,
}

#[derive(Debug, Deserialize)]
struct Credits {
    #[serde(default)]
    val: Option<f64>,
}

#[derive(Debug, Deserialize)]
struct Period {
    #[serde(default, rename = "type")]
    kind: Option<String>,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct CliUsage {
    #[serde(default)]
    status: Option<String>,
    #[serde(default)]
    plan: Option<String>,
    #[serde(default)]
    period: Option<String>,
    #[serde(default)]
    used_percent: Option<f64>,
    #[serde(default)]
    resets_at: Option<String>,
}

/// Read the limits for the Grok account signed in on this machine.
pub fn fetch() -> ProviderLimits {
    fetch_with_meta().limits
}

/// Read Grok's subscription windows with merged-account metadata.
pub fn fetch_with_meta() -> LimitsReading {
    let home = default_grok_home();
    fetch_home(home.as_deref(), &[], &[])
}

/// Use the same vendor quota reader with the account from this CLI home.
pub fn fetch_profile(home: &Path) -> ProviderLimits {
    let env = [
        ("GROK_HOME".to_string(), home.display().to_string()),
        (
            "GROK_LEADER_SOCKET".to_string(),
            home.join("l.sock").display().to_string(),
        ),
    ];
    fetch_profile_with_env(home, &env, &[])
}

/// Use the same vendor quota reader for an isolated Grok profile environment.
pub fn fetch_profile_with_env(
    home: &Path,
    environment: &[(String, String)],
    remove: &[&str],
) -> ProviderLimits {
    fetch_home(Some(home), environment, remove).limits
}

fn default_grok_home() -> Option<PathBuf> {
    std::env::var_os("GROK_HOME")
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .or_else(|| directories::UserDirs::new().map(|dirs| dirs.home_dir().join(".grok")))
}

fn fetch_home(
    home: Option<&Path>,
    environment: &[(String, String)],
    remove: &[&str],
) -> LimitsReading {
    let program = crate::vendor_cli::program("grok", GROK_DIRS);
    fetch_home_with_program(program.as_deref(), home, environment, remove)
}

fn fetch_home_with_program(
    program: Option<&Path>,
    home: Option<&Path>,
    environment: &[(String, String)],
    remove: &[&str],
) -> LimitsReading {
    if let Some(program) = program
        && let Some(reading) = cli_usage(program, home, environment, remove)
    {
        return reading;
    }

    let candidates = home.map(stored_accounts).unwrap_or_default();
    let now = now_ms();
    let mut live = Vec::new();
    let mut saw_expired = false;
    for candidate in candidates {
        if is_expired(candidate.expires_at_ms, now) {
            saw_expired = true;
        } else {
            live.push(candidate);
        }
    }
    let live = ordered_live_candidates(live);

    let mut last_note: Option<String> = None;
    for candidate in &live {
        let outcome = match candidate.kind {
            AccountKind::Cursor => crate::cursor::fetch_limits_for_token("grok", &candidate.key),
            AccountKind::Xai => fetch_xai_account(&candidate.key),
        };
        match outcome {
            Ok(reading) => return reading,
            Err(failure) => {
                last_note.get_or_insert(failure.into_note());
            }
        }
    }

    if let Some(note) = last_note {
        return unavailable(note);
    }
    if saw_expired {
        return unavailable(
            "The stored Grok login has expired. Run any `grok` command to refresh it.",
        );
    }
    unavailable("Not signed in to Grok, so its limits cannot be read.")
}

fn cli_usage(
    program: &Path,
    home: Option<&Path>,
    environment: &[(String, String)],
    remove: &[&str],
) -> Option<LimitsReading> {
    let raw = crate::vendor_cli::run_with_env(
        program,
        &["usage", "--json"],
        GROK_DIRS,
        CLI_TIMEOUT,
        environment,
        remove,
    )?;
    let parsed: CliUsage = serde_json::from_str(raw.trim()).ok()?;
    let limits = cli_reading(parsed, now_ms())?;
    let account_key = home.and_then(cursor_account_key);
    let is_merged = account_key.is_some();
    Some(LimitsReading {
        limits,
        account_key,
        is_merged,
    })
}

fn cli_reading(usage: CliUsage, observed_at_ms: i64) -> Option<ProviderLimits> {
    if usage
        .status
        .as_deref()
        .is_some_and(|status| !status.eq_ignore_ascii_case("ok"))
    {
        return None;
    }
    let percent = usage.used_percent?;
    if !percent.is_finite() || percent < 0.0 {
        return None;
    }
    let percent = percent.min(100.0);
    let label = normalize_period(usage.period.as_deref());
    let resets_at_ms = usage.resets_at.as_deref().and_then(parse_iso_ms);
    let plan = usage
        .plan
        .map(|name| name.trim().to_string())
        .filter(|name| !name.is_empty() && name.len() <= 160);
    Some(ProviderLimits {
        profile_id: None,
        source: "grok".to_string(),
        plan,
        windows: vec![UsageWindow {
            label,
            scope: None,
            percent,
            resets_at_ms,
            severity: LimitSeverity::from_percent(percent),
        }],
        observed_at_ms,
        note: None,
        stale: false,
    })
}

fn normalize_period(raw: Option<&str>) -> String {
    let value = raw.unwrap_or("").trim().to_ascii_lowercase();
    match value.as_str() {
        "weekly" | "week" | "7d" => "weekly".to_string(),
        "monthly" | "month" | "30d" => "monthly".to_string(),
        "daily" | "day" | "1d" => "daily".to_string(),
        "5-hour" | "5h" | "five_hour" | "five-hour" => "5-hour".to_string(),
        "" => "billing cycle".to_string(),
        other => other.to_string(),
    }
}

fn fetch_xai_account(token: &str) -> Result<LimitsReading, LimitsFailure> {
    let client = crate::http::client_builder()
        .timeout(Duration::from_secs(15))
        .connect_timeout(Duration::from_secs(10))
        .redirect(reqwest::redirect::Policy::none())
        .build()
        .map_err(|error| LimitsFailure::Transient(error.to_string()))?;

    let monthly = get(&client, token, BILLING_URL)?;
    let weekly = get(&client, token, &format!("{BILLING_URL}?format=credits")).ok();

    let mut windows = Vec::new();
    if let Some(window) = weekly.as_ref().and_then(weekly_window) {
        windows.push(window);
    }
    if let Some(window) = monthly_window(&monthly) {
        windows.push(window);
    }

    if windows.is_empty() {
        return Err(LimitsFailure::NoWindows(
            "xAI reported no usage windows for this account.".to_string(),
        ));
    }

    Ok(LimitsReading {
        limits: ProviderLimits {
            profile_id: None,
            source: "grok".to_string(),
            plan: None,
            windows,
            observed_at_ms: now_ms(),
            note: None,
            stale: false,
        },
        account_key: None,
        is_merged: false,
    })
}

fn get(
    client: &reqwest::blocking::Client,
    token: &str,
    url: &str,
) -> Result<BillingConfig, LimitsFailure> {
    let response = client
        .get(url)
        .bearer_auth(token)
        .header("x-xai-token-auth", TOKEN_AUTH)
        .header("accept", "application/json")
        .send()
        .map_err(|e| LimitsFailure::Transient(format!("Could not reach xAI: {e}")))?;

    if !response.status().is_success() {
        let status = response.status();
        return Err(
            if status == reqwest::StatusCode::UNAUTHORIZED
                || status == reqwest::StatusCode::FORBIDDEN
            {
                LimitsFailure::Auth(
                    "The stored Grok login was refused. Run any `grok` command to refresh it."
                        .to_string(),
                )
            } else if status == reqwest::StatusCode::TOO_MANY_REQUESTS {
                LimitsFailure::Transient(
                    "xAI is rate limiting the billing endpoint. Try again shortly.".to_string(),
                )
            } else {
                LimitsFailure::Transient(format!("xAI returned {status} for the billing endpoint."))
            },
        );
    }

    response
        .json::<BillingResponse>()
        .map_err(|e| LimitsFailure::Transient(format!("Could not read xAI's answer: {e}")))?
        .config
        .ok_or_else(|| {
            LimitsFailure::NoWindows("xAI answered without a billing configuration.".to_string())
        })
}

fn monthly_window(config: &BillingConfig) -> Option<UsageWindow> {
    let limit = config.monthly_limit.as_ref()?.val?;
    let used = config.used.as_ref()?.val?;
    if limit <= 0.0 {
        return None;
    }
    let percent = (used / limit * 100.0).clamp(0.0, 100.0);
    Some(UsageWindow {
        label: "monthly".to_string(),
        scope: None,
        percent,
        resets_at_ms: config.billing_period_end.as_deref().and_then(parse_iso_ms),
        severity: LimitSeverity::from_percent(percent),
    })
}

fn weekly_window(config: &BillingConfig) -> Option<UsageWindow> {
    let kind = config.current_period.as_ref()?.kind.as_deref()?;
    if kind != "USAGE_PERIOD_TYPE_WEEKLY" {
        return None;
    }
    let percent = config.credit_usage_percent.unwrap_or(0.0).clamp(0.0, 100.0);
    Some(UsageWindow {
        label: "weekly".to_string(),
        scope: None,
        percent,
        resets_at_ms: config.billing_period_end.as_deref().and_then(parse_iso_ms),
        severity: LimitSeverity::from_percent(percent),
    })
}

fn stored_accounts(home: &Path) -> Vec<AccountCandidate> {
    let Ok(raw) = std::fs::read_to_string(home.join("auth.json")) else {
        return Vec::new();
    };
    parse_stored_accounts(&raw)
}

fn parse_stored_accounts(raw: &str) -> Vec<AccountCandidate> {
    let Ok(accounts) = serde_json::from_str::<StoredAccounts>(raw) else {
        return Vec::new();
    };
    accounts
        .0
        .into_iter()
        .filter(|(_, account)| !account.key.trim().is_empty())
        .map(|(entry_key, account)| AccountCandidate {
            kind: account_kind(&entry_key, &account),
            expires_at_ms: account.expires_at.as_deref().and_then(parse_iso_ms),
            created_at_ms: account.create_time.as_deref().and_then(parse_iso_ms),
            key: account.key,
        })
        .collect()
}

fn cursor_account_key(home: &Path) -> Option<String> {
    stored_accounts(home)
        .into_iter()
        .filter(|candidate| candidate.kind == AccountKind::Cursor)
        .max_by_key(|candidate| {
            (
                candidate.expires_at_ms.unwrap_or(0),
                candidate.created_at_ms.unwrap_or(0),
            )
        })
        .map(|candidate| crate::cursor::account_key(&candidate.key))
}

fn ordered_live_candidates(mut live: Vec<AccountCandidate>) -> Vec<AccountCandidate> {
    live.sort_by(|a, b| {
        (
            b.expires_at_ms.unwrap_or(0),
            b.created_at_ms.unwrap_or(0),
            b.kind == AccountKind::Cursor,
        )
            .cmp(&(
                a.expires_at_ms.unwrap_or(0),
                a.created_at_ms.unwrap_or(0),
                a.kind == AccountKind::Cursor,
            ))
    });
    let mut best = Vec::new();
    for candidate in live {
        if !best
            .iter()
            .any(|seen: &AccountCandidate| seen.kind == candidate.kind)
        {
            best.push(candidate);
        }
    }
    best
}

fn account_kind(entry_key: &str, account: &StoredAccount) -> AccountKind {
    if entry_key.starts_with("cursor::")
        || account.oidc_issuer.as_deref().is_some_and(is_cursor_host)
        || crate::discover::jwt_issuer(&account.key)
            .as_deref()
            .is_some_and(is_cursor_host)
    {
        AccountKind::Cursor
    } else {
        AccountKind::Xai
    }
}

fn is_cursor_host(value: &str) -> bool {
    let host = value
        .trim()
        .trim_start_matches("https://")
        .trim_start_matches("http://")
        .split(['/', ':', '?'])
        .next()
        .unwrap_or("");
    host.eq_ignore_ascii_case("cursor.com")
        || host.eq_ignore_ascii_case("cursor.sh")
        || host.ends_with(".cursor.com")
        || host.ends_with(".cursor.sh")
}

fn is_expired(expires_at_ms: Option<i64>, now: i64) -> bool {
    expires_at_ms.is_some_and(|ms| ms <= now.saturating_add(60_000))
}

fn unavailable(note: impl Into<String>) -> LimitsReading {
    LimitsReading {
        limits: ProviderLimits::unavailable("grok", note),
        account_key: None,
        is_merged: false,
    }
}

fn now_ms() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0)
}

fn parse_iso_ms(raw: &str) -> Option<i64> {
    raw.parse::<jiff::Timestamp>()
        .ok()
        .map(|t| t.as_millisecond())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_profile_home_supplies_only_its_own_account() {
        let work = tempfile::tempdir().unwrap();
        let personal = tempfile::tempdir().unwrap();
        for (root, key) in [(&work, "work-fixture"), (&personal, "personal-fixture")] {
            std::fs::write(
                root.path().join("auth.json"),
                format!(r#"{{"fixture":{{"key":"{key}"}}}}"#),
            )
            .unwrap();
        }
        assert_eq!(stored_accounts(work.path())[0].key, "work-fixture");
        assert_eq!(stored_accounts(personal.path())[0].key, "personal-fixture");
        assert!(stored_accounts(&work.path().join("missing")).is_empty());
    }

    #[test]
    fn unified_cursor_session_is_classified_separately_from_legacy_xai() {
        use base64::Engine;
        let payload = base64::engine::general_purpose::URL_SAFE_NO_PAD
            .encode(r#"{"iss":"https://authentication.cursor.sh","sub":"example-user"}"#);
        let synthetic_token = format!("header.{payload}.signature");
        let raw = serde_json::json!({
            "cursor::session": {
                "key": synthetic_token,
                "auth_mode": "oidc",
                "create_time": "2026-12-01T17:24:19Z",
                "expires_at": "2027-01-30T17:24:19Z",
                "oidc_issuer": "https://cursor.com"
            },
            "https://auth.x.ai::example-client": {
                "key": "token-xai",
                "auth_mode": "oidc",
                "create_time": "2026-12-01T17:22:54Z",
                "expires_at": "2026-12-01T23:22:54Z",
                "oidc_issuer": "https://auth.x.ai"
            }
        })
        .to_string();
        let accounts = parse_stored_accounts(&raw);
        let ordered = ordered_live_candidates(accounts);
        assert_eq!(ordered.len(), 2);
        assert_eq!(ordered[0].kind, AccountKind::Cursor);
        assert_eq!(ordered[1].kind, AccountKind::Xai);
        assert_eq!(ordered[1].key, "token-xai");
    }

    #[test]
    fn the_entry_that_lasts_longest_is_the_one_used() {
        let raw = r#"{
            "a": {"key": "old", "expires_at": "2026-08-01T00:00:00Z"},
            "b": {"key": "new", "expires_at": "2026-09-01T00:00:00Z"}
        }"#;
        let best = ordered_live_candidates(parse_stored_accounts(raw));
        assert_eq!(best.len(), 1);
        assert_eq!(best[0].key, "new");
    }

    #[test]
    fn cursor_host_check_rejects_spoofed_domains() {
        assert!(is_cursor_host("https://cursor.com"));
        assert!(is_cursor_host("https://authentication.cursor.sh/oauth"));
        assert!(!is_cursor_host("https://auth.x.ai"));
        assert!(!is_cursor_host("https://evilcursor.com"));
    }

    #[test]
    fn cli_usage_json_maps_unified_weekly_window() {
        let parsed: CliUsage = serde_json::from_str(
            r#"{
                "status": "ok",
                "plan": "Plus",
                "period": "weekly",
                "usedPercent": 12.5,
                "resetsAt": "2026-12-10T18:02:36Z",
                "payAsYouGo": {"mode": "unlimited", "usedCents": 0},
                "partialFailure": null
            }"#,
        )
        .unwrap();
        let limits = cli_reading(parsed, 1_796_669_000_000).unwrap();
        assert_eq!(limits.source, "grok");
        assert_eq!(limits.plan.as_deref(), Some("Plus"));
        assert_eq!(limits.windows.len(), 1);
        assert_eq!(limits.windows[0].label, "weekly");
        assert_eq!(limits.windows[0].percent, 12.5);
        assert_eq!(limits.windows[0].resets_at_ms, Some(1_796_925_756_000));
        assert_eq!(limits.windows[0].severity, LimitSeverity::Normal);
    }

    #[test]
    fn cli_usage_rejects_non_ok_or_missing_percent() {
        let bad: CliUsage =
            serde_json::from_str(r#"{"status":"error","usedPercent":0.0}"#).unwrap();
        assert!(cli_reading(bad, 1).is_none());
        let missing: CliUsage = serde_json::from_str(r#"{"status":"ok"}"#).unwrap();
        assert!(cli_reading(missing, 1).is_none());
    }

    #[test]
    fn the_monthly_window_is_the_share_of_the_allowance_spent() {
        let config: BillingConfig = serde_json::from_str(
            r#"{"monthlyLimit": {"val": 15000}, "used": {"val": 4597},
                "billingPeriodEnd": "2026-09-01T00:00:00+00:00"}"#,
        )
        .unwrap();
        let window = monthly_window(&config).unwrap();
        assert_eq!(window.label, "monthly");
        assert!((window.percent - 30.646).abs() < 0.01);
        assert!(window.resets_at_ms.is_some());
        assert_eq!(window.severity, LimitSeverity::Normal);
    }

    #[test]
    fn an_account_with_no_monthly_allowance_reports_no_monthly_window() {
        let config: BillingConfig =
            serde_json::from_str(r#"{"monthlyLimit": {"val": 0}, "used": {"val": 12}}"#).unwrap();
        assert!(monthly_window(&config).is_none());
    }

    #[test]
    fn the_weekly_window_carries_the_vendors_own_percentage() {
        let config: BillingConfig = serde_json::from_str(
            r#"{"currentPeriod": {"type": "USAGE_PERIOD_TYPE_WEEKLY"},
                "creditUsagePercent": 99.0,
                "billingPeriodEnd": "2026-08-08T21:34:24.186519+00:00"}"#,
        )
        .unwrap();
        let window = weekly_window(&config).unwrap();
        assert_eq!(window.label, "weekly");
        assert_eq!(window.percent, 99.0);
        assert_eq!(window.severity, LimitSeverity::Critical);
    }

    #[test]
    fn a_fresh_period_without_a_percentage_is_nothing_used_rather_than_nothing_known() {
        let config: BillingConfig = serde_json::from_str(
            r#"{"currentPeriod": {"type": "USAGE_PERIOD_TYPE_WEEKLY"},
                "billingPeriodEnd": "2026-08-08T21:34:24Z"}"#,
        )
        .unwrap();
        assert_eq!(weekly_window(&config).unwrap().percent, 0.0);
    }

    #[test]
    fn a_period_that_is_not_weekly_is_not_reported_as_a_week() {
        let config: BillingConfig = serde_json::from_str(
            r#"{"currentPeriod": {"type": "USAGE_PERIOD_TYPE_MONTHLY"},
                "creditUsagePercent": 40.0}"#,
        )
        .unwrap();
        assert!(weekly_window(&config).is_none());
    }

    #[cfg(unix)]
    #[test]
    fn cli_usage_runs_before_stored_account_http_fallback() {
        use base64::Engine;
        use std::os::unix::fs::PermissionsExt;

        let dir = tempfile::tempdir().unwrap();
        let bin = dir.path().join("bin");
        let home = dir.path().join("home");
        std::fs::create_dir_all(&bin).unwrap();
        std::fs::create_dir_all(&home).unwrap();

        let grok = bin.join("grok");
        std::fs::write(
            &grok,
            "#!/bin/sh\nprintf '%s\\n' '{\"status\":\"ok\",\"plan\":\"Plus\",\"period\":\"weekly\",\"usedPercent\":7.5,\"resetsAt\":\"2026-12-10T18:02:36Z\"}'\n",
        )
        .unwrap();
        std::fs::set_permissions(&grok, std::fs::Permissions::from_mode(0o755)).unwrap();

        let payload = base64::engine::general_purpose::URL_SAFE_NO_PAD
            .encode(r#"{"iss":"https://authentication.cursor.sh","sub":"example-user"}"#);
        let token = format!("header.{payload}.signature");
        std::fs::write(
            home.join("auth.json"),
            serde_json::json!({
                "cursor::session": {
                    "key": token,
                    "expires_at": "2027-01-30T17:24:19Z",
                    "oidc_issuer": "https://cursor.com"
                }
            })
            .to_string(),
        )
        .unwrap();

        let reading = fetch_home_with_program(Some(&grok), Some(&home), &[], &[]);
        assert!(reading.limits.has_reading());
        assert_eq!(reading.limits.plan.as_deref(), Some("Plus"));
        assert_eq!(reading.limits.windows[0].label, "weekly");
        assert_eq!(reading.limits.windows[0].percent, 7.5);
        assert!(reading.is_merged);
        assert_eq!(
            reading.account_key.as_deref(),
            Some(crate::cursor::account_key(&token).as_str())
        );
    }
}
