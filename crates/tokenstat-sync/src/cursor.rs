// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
//
//! Cursor remote usage fetch.
//!
//! Preferred path: the newest unexpired Bearer JWT on this machine, from the
//! Cursor app's own state database or the credential store `cursor-agent login`
//! writes (see `discover`), calling
//! `POST https://api2.cursor.sh/aiserver.v1.DashboardService/GetFilteredUsageEvents`.
//!
//! Fallback: pasted `WorkosCursorSessionToken` against the dashboard CSV export.
//! Tokens stay on this machine. They are never written into the archive.

use std::collections::{BTreeMap, HashMap, HashSet};
use std::fs;

use serde::Deserialize;
use tokenstat_core::limits::{LimitSeverity, ProviderLimits, UsageWindow};
use tokenstat_core::{
    BillingMode, Confidence, Counters, EventId, Extras, SourceId, Store, Timestamp, UsageEvent,
};

use crate::creds::{self, CursorToken, TokenSource, cache_is_fresh, cache_path};
use crate::{FETCH_TTL, FetchReport, Vendor};

const CSV_URL: &str = "https://cursor.com/api/dashboard/export-usage-events-csv?strategy=tokens";
const PERIOD_USAGE_URL: &str =
    "https://api2.cursor.sh/aiserver.v1.DashboardService/GetCurrentPeriodUsage";
const PLAN_INFO_URL: &str = "https://api2.cursor.sh/aiserver.v1.DashboardService/GetPlanInfo";
const EVENTS_URL: &str =
    "https://api2.cursor.sh/aiserver.v1.DashboardService/GetFilteredUsageEvents";

/// Store a Cursor session token for later fetches.
pub fn auth(token: &str) -> anyhow::Result<std::path::PathBuf> {
    let path = creds::save_token(Vendor::Cursor, token)?;
    Ok(path)
}

/// Prefer a live keychain token; otherwise require a stored/pasted one.
pub fn auth_auto() -> anyhow::Result<(std::path::PathBuf, TokenSource)> {
    let discovered = crate::discover::cursor_sign_in();
    if let crate::discover::CursorSignIn::Live(_) = discovered {
        // Do not persist discovered tokens: they rotate in the keychain and a
        // stored copy would shadow the live one after expiry.
        let path = creds::session_path(Vendor::Cursor)?;
        return Ok((path, TokenSource::Discovered));
    }
    if let crate::discover::CursorSignIn::Lapsed {
        expired_at_ms: expired_ms,
    } = discovered
    {
        anyhow::bail!(
            "Cursor's sign-in on this machine expired on {}. Open the Cursor app, \
             or run `cursor-agent login`, then try again.",
            expiry_day(expired_ms)
        );
    }
    #[cfg(target_os = "macos")]
    if crate::discover::cursor_safe_storage_unreadable() {
        anyhow::bail!(
            "Cursor has a saved sign-in, but its Keychain item could not be read. Allow access in Account → Plan limits, then retry."
        );
    }
    anyhow::bail!(
        "no Cursor sign-in found. Sign in to the Cursor app or run `cursor-agent login`, \
         or pass --token with a WorkosCursorSessionToken from cursor.com cookies."
    )
}

pub fn logout() -> anyhow::Result<()> {
    creds::clear_token(Vendor::Cursor)?;
    Ok(())
}

/// A plan-limit reading alongside the account identity that produced it,
/// so merged Cursor and Grok Build accounts can be recognized as one plan.
#[derive(Debug, Clone)]
pub struct LimitsReading {
    pub limits: ProviderLimits,
    pub account_key: Option<String>,
    pub is_merged: bool,
}

pub(crate) enum LimitsFailure {
    Auth(String),
    NoWindows(String),
    Transient(String),
}

impl LimitsFailure {
    pub(crate) fn into_note(self) -> String {
        match self {
            Self::Auth(note) | Self::NoWindows(note) | Self::Transient(note) => note,
        }
    }
}

/// Read Cursor's own subscription windows from its dashboard summary.
pub fn limits() -> ProviderLimits {
    limits_with_meta().limits
}

/// Read Cursor's subscription windows with merged-account metadata.
pub fn limits_with_meta() -> LimitsReading {
    let token = match creds::cursor_token() {
        Ok(CursorToken::Token(token, _)) => token,
        Ok(CursorToken::Lapsed(expired_ms)) => {
            return unavailable_reading(format!(
                "Cursor's sign-in on this machine expired on {}. Open the Cursor app, \
                 or run `cursor-agent login`, to read its limits again.",
                expiry_day(expired_ms)
            ));
        }
        Ok(CursorToken::Missing) | Err(_) => {
            #[cfg(target_os = "macos")]
            if crate::discover::cursor_safe_storage_unreadable() {
                return unavailable_reading(
                    "Cursor's saved sign-in is unavailable in Keychain. Allow access to read its plan limits."
                        .to_string(),
                );
            }
            return unavailable_reading(
                "No Cursor session was found, so its limits cannot be read.".to_string(),
            );
        }
    };
    match fetch_limits_for_token("cursor", &token) {
        Ok(reading) => reading,
        Err(failure) => unavailable_reading(failure.into_note()),
    }
}

pub(crate) fn fetch_limits_for_token(
    source: &str,
    token: &str,
) -> Result<LimitsReading, LimitsFailure> {
    let vendor = if source == "grok" { "Grok" } else { "Cursor" };
    let client = crate::http::client_builder()
        .timeout(std::time::Duration::from_secs(15))
        .connect_timeout(std::time::Duration::from_secs(10))
        .redirect(reqwest::redirect::Policy::none())
        .build()
        .map_err(|error| {
            LimitsFailure::Transient(format!("Could not prepare the {vendor} request: {error}"))
        })?;
    let mut request = client
        .post(PERIOD_USAGE_URL)
        .header("Content-Type", "application/json")
        .json(&serde_json::json!({}))
        .header("Referer", "https://cursor.com/settings");
    let bearer = looks_like_jwt(token);
    request = authorize(request, token);
    let response = request
        .send()
        .map_err(|error| LimitsFailure::Transient(format!("Could not reach {vendor}: {error}")))?;
    if !response.status().is_success() {
        let status = response.status();
        if status == reqwest::StatusCode::UNAUTHORIZED || status == reqwest::StatusCode::FORBIDDEN {
            let note = if source == "grok" {
                "The stored Grok login was refused. Run any `grok` command to refresh it."
                    .to_string()
            } else if bearer {
                "Cursor rejected the sign-in found on this machine. Open the Cursor app, \
                 or run `cursor-agent login`, to read its limits again."
                    .to_string()
            } else {
                "Cursor rejected the saved session token. Run `tokenstat auth cursor` \
                 after signing in to the Cursor app."
                    .to_string()
            };
            return Err(LimitsFailure::Auth(note));
        }
        if status == reqwest::StatusCode::TOO_MANY_REQUESTS {
            return Err(LimitsFailure::Transient(format!(
                "{vendor} is rate limiting its usage endpoint. Try again shortly."
            )));
        }
        return Err(LimitsFailure::Transient(format!(
            "{vendor} returned {status} for its usage endpoint."
        )));
    }
    let body: serde_json::Value = response.json().map_err(|error| {
        LimitsFailure::Transient(format!("Could not read {vendor}'s usage answer: {error}"))
    })?;
    let observed_at_ms = now_ms();
    let plan_info = cached_plan_info(&client, token);
    let (windows, plan) = parse_period_usage(&body, plan_info.as_ref(), observed_at_ms);
    if windows.is_empty() {
        return Err(LimitsFailure::NoWindows(format!(
            "{vendor} reported no subscription usage windows."
        )));
    }
    Ok(LimitsReading {
        limits: ProviderLimits {
            profile_id: None,
            source: source.to_string(),
            plan,
            windows,
            observed_at_ms,
            note: None,
            stale: false,
        },
        account_key: Some(account_key(token)),
        is_merged: plan_info.as_ref().is_some_and(|info| info.is_merged),
    })
}

fn parse_period_usage(
    body: &serde_json::Value,
    plan_info: Option<&PlanInfo>,
    observed_at_ms: i64,
) -> (Vec<UsageWindow>, Option<String>) {
    let mut windows = [
        (
            "5-hour",
            ["rolling5h", "fiveHour", "five_hour", "5h"].as_slice(),
        ),
        (
            "weekly",
            ["weekly", "sevenDay", "seven_day", "7d"].as_slice(),
        ),
        ("monthly", ["monthly", "month", "30d"].as_slice()),
    ]
    .into_iter()
    .filter_map(|(label, keys)| {
        let value = find_named_object(body, keys)?;
        let percent = number(value, &["usagePercent", "usedPercent", "percentUsed"])?;
        if !percent.is_finite() || !(0.0..=100.0).contains(&percent) {
            return None;
        }
        Some(UsageWindow {
            label: label.to_string(),
            scope: None,
            percent,
            resets_at_ms: reset_at_ms(value, observed_at_ms),
            severity: LimitSeverity::from_percent(percent),
        })
    })
    .collect::<Vec<_>>();
    if windows.is_empty()
        && let Some(plan) = body.get("planUsage").or_else(|| {
            body.get("individualUsage")
                .and_then(|usage| usage.get("plan"))
        })
        && let Some(percent) = number(
            plan,
            &["totalPercentUsed", "apiPercentUsed", "autoPercentUsed"],
        )
        && percent.is_finite()
        && (0.0..=100.0).contains(&percent)
    {
        let label = plan_info
            .and_then(|info| info.period.clone())
            .unwrap_or_else(|| "billing cycle".to_string());
        windows.push(UsageWindow {
            label,
            scope: None,
            percent,
            resets_at_ms: body.get("billingCycleEnd").and_then(epoch_or_iso_ms),
            severity: LimitSeverity::from_percent(percent),
        });
    }
    let plan = string_value(body, &["plan", "membershipType", "planName", "planType"])
        .or_else(|| plan_info.and_then(|info| info.plan.clone()));
    (windows, plan)
}

fn unavailable_reading(note: String) -> LimitsReading {
    LimitsReading {
        limits: unavailable_limits(note),
        account_key: None,
        is_merged: false,
    }
}

fn authorize(
    request: reqwest::blocking::RequestBuilder,
    token: &str,
) -> reqwest::blocking::RequestBuilder {
    if looks_like_jwt(token) {
        request.bearer_auth(token.trim())
    } else {
        request.header(
            "Cookie",
            format!("WorkosCursorSessionToken={}", token.trim()),
        )
    }
}

/// How long plan metadata is trusted before it is asked for again. A plan
/// changes when somebody upgrades, which is rare next to a limits refresh, and
/// asking every time doubled the requests and the worst-case wait.
const PLAN_TTL: std::time::Duration = std::time::Duration::from_secs(6 * 60 * 60);

#[derive(Debug, Clone, Default, PartialEq, Eq, Deserialize, serde::Serialize)]
#[serde(rename_all = "camelCase")]
struct PlanInfo {
    #[serde(default)]
    plan: Option<String>,
    #[serde(default)]
    period: Option<String>,
    #[serde(default)]
    is_merged: bool,
}

#[derive(Debug, Deserialize, serde::Serialize)]
#[serde(rename_all = "camelCase")]
struct CachedPlanInfo {
    account: String,
    #[serde(flatten)]
    info: PlanInfo,
}

fn cached_plan_info(client: &reqwest::blocking::Client, token: &str) -> Option<PlanInfo> {
    let account = account_key(token);
    let path = cache_path(Vendor::Cursor, &format!("{account}-plan-info.json")).ok();
    if let Some(path) = &path
        && cache_is_fresh(path, PLAN_TTL)
        && let Some(info) = fs::read_to_string(path)
            .ok()
            .and_then(|text| cached_plan_info_for(&text, &account))
    {
        return Some(info);
    }
    let info = fetch_plan_info(client, token)?;
    if let Some(path) = &path
        && let Ok(record) = serde_json::to_string(&CachedPlanInfo {
            account,
            info: info.clone(),
        })
    {
        let _ = crate::snapshot::write_private_atomically(path, &record);
    }
    Some(info)
}

fn cached_plan_info_for(text: &str, account: &str) -> Option<PlanInfo> {
    let record: CachedPlanInfo = serde_json::from_str(text).ok()?;
    (record.account == account).then_some(record.info)
}

/// Which account a token signs in, as a hash: the JWT subject when there is
/// one, the token itself otherwise.
pub(crate) fn account_key(token: &str) -> String {
    use sha2::{Digest, Sha256};
    let subject = crate::discover::jwt_subject(token).unwrap_or_else(|| token.trim().to_string());
    Sha256::digest(subject.as_bytes())
        .iter()
        .map(|byte| format!("{byte:02x}"))
        .collect()
}

fn fetch_plan_info(client: &reqwest::blocking::Client, token: &str) -> Option<PlanInfo> {
    let request = client
        .post(PLAN_INFO_URL)
        .header("Content-Type", "application/json")
        .json(&serde_json::json!({}));
    let response = authorize(request, token).send().ok()?;
    if !response.status().is_success() {
        return None;
    }
    let body: serde_json::Value = response.json().ok()?;
    plan_info_from(&body)
}

fn plan_info_from(body: &serde_json::Value) -> Option<PlanInfo> {
    let plan = body
        .pointer("/planInfo/planName")
        .and_then(serde_json::Value::as_str)
        .map(str::trim)
        .filter(|name| !name.is_empty())
        .map(str::to_string);
    let period = body
        .pointer("/planInfo/includedUsagePeriod")
        .and_then(serde_json::Value::as_str)
        .and_then(included_usage_period)
        .map(str::to_string);
    let is_merged = body
        .get("isMerged")
        .and_then(serde_json::Value::as_bool)
        .unwrap_or(false);
    (plan.is_some() || period.is_some() || is_merged).then_some(PlanInfo {
        plan,
        period,
        is_merged,
    })
}

fn included_usage_period(raw: &str) -> Option<&'static str> {
    match raw.trim() {
        "INCLUDED_USAGE_PERIOD_WEEKLY" => Some("weekly"),
        "INCLUDED_USAGE_PERIOD_MONTHLY" => Some("monthly"),
        "INCLUDED_USAGE_PERIOD_DAILY" => Some("daily"),
        _ => None,
    }
}

/// A calendar day for a sentence, in UTC, since this only says roughly when.
fn expiry_day(ms: i64) -> String {
    jiff::Timestamp::from_millisecond(ms)
        .map(|timestamp| timestamp.strftime("%Y-%m-%d").to_string())
        .unwrap_or_else(|_| "an earlier date".to_string())
}

fn unavailable_limits(note: String) -> ProviderLimits {
    ProviderLimits::unavailable("cursor", note)
}

fn find_named_object<'a>(
    value: &'a serde_json::Value,
    names: &[&str],
) -> Option<&'a serde_json::Value> {
    match value {
        serde_json::Value::Object(object) => {
            for name in names {
                if let Some(value) = object.get(*name)
                    && value.is_object()
                {
                    return Some(value);
                }
            }
            object
                .values()
                .find_map(|value| find_named_object(value, names))
        }
        serde_json::Value::Array(values) => values
            .iter()
            .find_map(|value| find_named_object(value, names)),
        _ => None,
    }
}

fn number(value: &serde_json::Value, names: &[&str]) -> Option<f64> {
    names.iter().find_map(|name| value.get(*name)?.as_f64())
}

fn string_value(value: &serde_json::Value, names: &[&str]) -> Option<String> {
    names
        .iter()
        .find_map(|name| value.get(*name)?.as_str().map(str::to_string))
}

fn epoch_or_iso_ms(value: &serde_json::Value) -> Option<i64> {
    if let Some(ms) = value.as_i64() {
        return Some(ms);
    }
    let raw = value.as_str()?;
    if let Ok(ms) = raw.parse::<i64>() {
        return Some(ms);
    }
    raw.parse::<jiff::Timestamp>()
        .ok()
        .map(|timestamp| timestamp.as_millisecond())
}

fn reset_at_ms(value: &serde_json::Value, observed_at_ms: i64) -> Option<i64> {
    for key in ["resetAtMs", "resetsAtMs"] {
        if let Some(ms) = value.get(key).and_then(serde_json::Value::as_i64) {
            return Some(ms);
        }
    }
    for key in ["resetInSec", "resetInSeconds", "resetsInSeconds"] {
        if let Some(seconds) = value.get(key).and_then(serde_json::Value::as_i64) {
            return Some(observed_at_ms.saturating_add(seconds.saturating_mul(1000)));
        }
    }
    for key in ["resetAt", "resetsAt", "resetTime"] {
        if let Some(raw) = value.get(key).and_then(serde_json::Value::as_str)
            && let Ok(timestamp) = raw.parse::<jiff::Timestamp>()
        {
            return Some(timestamp.as_millisecond());
        }
    }
    None
}

fn now_ms() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|duration| duration.as_millis() as i64)
        .unwrap_or(0)
}

/// Pull Cursor usage into the archive, using the on-disk cache when fresh.
pub fn fetch_into(
    store: &mut Store,
    tz: &jiff::tz::TimeZone,
    force: bool,
) -> anyhow::Result<FetchReport> {
    let (token, source) = match creds::cursor_token()? {
        CursorToken::Token(token, source) => (token, source),
        CursorToken::Lapsed(expired_ms) => return Ok(no_token_report(Some(expired_ms), false)),
        CursorToken::Missing => {
            #[cfg(target_os = "macos")]
            let inaccessible = crate::discover::cursor_safe_storage_unreadable();
            #[cfg(not(target_os = "macos"))]
            let inaccessible = false;
            return Ok(no_token_report(None, inaccessible));
        }
    };

    let use_bearer = looks_like_jwt(&token);
    let cache_name = if use_bearer {
        "usage-events.json"
    } else {
        "usage.csv"
    };
    let account = account_key(&token);
    let cache = cache_path(Vendor::Cursor, &format!("{account}-{cache_name}"))?;

    let parse = |raw: &str| {
        if use_bearer {
            parse_events_json(raw)
        } else {
            parse_csv(raw)
        }
    };
    let cached = (!force && cache_is_fresh(&cache, FETCH_TTL))
        .then(|| {
            fs::read_to_string(&cache)
                .ok()
                .and_then(|raw| parse(&raw).ok())
        })
        .flatten();
    let (mut events, from_cache) = if let Some(events) = cached {
        (events, true)
    } else {
        let raw = if use_bearer {
            download_events_json(&token)?
        } else {
            download_csv(&token)?
        };
        let events = parse(&raw)?;
        crate::snapshot::write_private_atomically(&cache, &raw).map_err(|e| anyhow::anyhow!(e))?;
        (events, false)
    };
    if !use_bearer {
        reuse_archived_csv_ids(store, &account, &mut events)?;
    }

    let n = events.len();
    store.insert_events(&events, tz)?;
    let src = match source {
        TokenSource::Env => "env",
        TokenSource::Stored => "stored",
        TokenSource::Discovered => "cursor keychain",
    };
    let hourly = match crate::cursor_daily::fetch_into(store, tz, &token, &account, force) {
        Ok(outcome) => {
            let note = format!(", {} hourly totals added", outcome.rows);
            (outcome.rows as usize, outcome.from_cache, note)
        }
        Err(error) => (0, true, format!(", hourly totals unavailable: {error}")),
    };
    Ok(FetchReport {
        vendor: "cursor",
        events: n + hourly.0,
        from_cache: from_cache && hourly.1,
        skipped_no_token: false,
        failed: false,
        message: Some(format!(
            "Cursor: {n} usage events{} (auth via {src})",
            hourly.2
        )),
    })
}

fn no_token_report(lapsed_at_ms: Option<i64>, inaccessible: bool) -> FetchReport {
    let message = match lapsed_at_ms {
        Some(expired_ms) => format!(
            "Cursor's sign-in expired on {}. Open the Cursor app, or run `cursor-agent login`.",
            expiry_day(expired_ms)
        ),
        None if inaccessible => "Cursor's saved sign-in is unavailable in Keychain. Allow access in Account → Plan limits, then retry the usage fetch.".into(),
        None => "no Cursor token. Sign in to the Cursor app, run `cursor-agent login`, or: \
                 tokenstat auth cursor --token <WorkosCursorSessionToken>"
            .into(),
    };
    FetchReport {
        vendor: "cursor",
        skipped_no_token: true,
        message: Some(message),
        ..FetchReport::default()
    }
}

fn looks_like_jwt(token: &str) -> bool {
    let t = token.trim();
    t.matches('.').count() == 2 && !t.contains("%3A%3A") && !t.contains("::")
}

fn download_events_json(access_token: &str) -> anyhow::Result<String> {
    let client = crate::http::client_builder()
        .timeout(std::time::Duration::from_secs(60))
        .connect_timeout(std::time::Duration::from_secs(10))
        .redirect(reqwest::redirect::Policy::none())
        .user_agent(format!("tokenstat/{}", env!("CARGO_PKG_VERSION")))
        .build()?;

    let mut all: Vec<serde_json::Value> = Vec::new();
    let mut page: u32 = 1;
    loop {
        let body = serde_json::json!({ "page": page, "pageSize": 200 });
        let resp = client
            .post(EVENTS_URL)
            .bearer_auth(access_token.trim())
            .header("Content-Type", "application/json")
            .body(serde_json::to_vec(&body)?)
            .send()?;

        if resp.status() == reqwest::StatusCode::TOO_MANY_REQUESTS {
            let retry = resp
                .headers()
                .get("retry-after")
                .and_then(|v| v.to_str().ok())
                .unwrap_or("60");
            anyhow::bail!("Cursor rate limited. Retry after {retry}s.");
        }
        if resp.status() == reqwest::StatusCode::UNAUTHORIZED
            || resp.status() == reqwest::StatusCode::FORBIDDEN
        {
            anyhow::bail!(
                "Cursor access token rejected ({}). Sign in to the Cursor app again.",
                resp.status()
            );
        }
        if !resp.status().is_success() {
            anyhow::bail!("Cursor usage events returned {}", resp.status());
        }

        let text = resp.text()?;
        let root: EventsResponse = serde_json::from_str(&text)?;
        let total = root.total_usage_events_count;
        let batch = root.usage_events_display;
        if batch.is_empty() {
            break;
        }
        let n = batch.len();
        all.extend(batch);
        if (total > 0 && all.len() as u64 >= total) || n < 200 {
            break;
        }
        page += 1;
        if page > 50 {
            break;
        }
    }

    Ok(serde_json::to_string(&EventsResponse {
        total_usage_events_count: all.len() as u64,
        usage_events_display: all,
    })?)
}

#[derive(Debug, Deserialize, serde::Serialize)]
struct EventsResponse {
    #[serde(
        rename = "totalUsageEventsCount",
        default,
        deserialize_with = "deserialize_count"
    )]
    total_usage_events_count: u64,
    #[serde(rename = "usageEventsDisplay")]
    usage_events_display: Vec<serde_json::Value>,
}

#[derive(Debug, Deserialize)]
struct RemoteEvent {
    timestamp: Option<serde_json::Value>,
    model: Option<String>,
    kind: Option<String>,
    #[serde(rename = "conversationId")]
    conversation_id: Option<String>,
    #[serde(rename = "tokenUsage")]
    token_usage: Option<TokenUsage>,
}

#[derive(Debug, Deserialize)]
struct TokenUsage {
    #[serde(
        rename = "inputTokens",
        default,
        deserialize_with = "deserialize_optional_count"
    )]
    input: Option<u64>,
    #[serde(
        rename = "outputTokens",
        default,
        deserialize_with = "deserialize_optional_count"
    )]
    output: Option<u64>,
    #[serde(
        rename = "cacheReadTokens",
        default,
        deserialize_with = "deserialize_optional_count"
    )]
    cache_read: Option<u64>,
    #[serde(
        rename = "cacheWriteTokens",
        default,
        deserialize_with = "deserialize_optional_count"
    )]
    cache_write: Option<u64>,
}

fn deserialize_optional_count<'de, D: serde::Deserializer<'de>>(
    deserializer: D,
) -> Result<Option<u64>, D::Error> {
    let value = Option::<serde_json::Value>::deserialize(deserializer)?;
    Ok(value.as_ref().and_then(|value| {
        value
            .as_u64()
            .or_else(|| value.as_str().and_then(|text| text.parse().ok()))
    }))
}

fn deserialize_count<'de, D: serde::Deserializer<'de>>(deserializer: D) -> Result<u64, D::Error> {
    Ok(deserialize_optional_count(deserializer)?.unwrap_or(0))
}

fn parse_events_json(text: &str) -> anyhow::Result<Vec<UsageEvent>> {
    let root: EventsResponse = serde_json::from_str(text)?;
    let mut events = Vec::new();
    for raw in root.usage_events_display.iter() {
        let ev: RemoteEvent = match serde_json::from_value(raw.clone()) {
            Ok(e) => e,
            Err(_) => continue,
        };
        let Some(tu) = ev.token_usage else {
            continue;
        };
        let (input, output, cache_read, cache_write) =
            (tu.input, tu.output, tu.cache_read, tu.cache_write);
        if [input, output, cache_read, cache_write]
            .into_iter()
            .all(|value| value.unwrap_or(0) == 0)
        {
            continue;
        }
        let model = ev
            .model
            .as_deref()
            .filter(|s| !s.is_empty())
            .unwrap_or("cursor-unknown");
        let Some(ts_ms) = ev.timestamp.as_ref().and_then(|value| {
            value.as_i64().or_else(|| {
                value.as_str().and_then(|text| {
                    text.parse().ok().or_else(|| {
                        text.parse::<jiff::Timestamp>()
                            .ok()
                            .map(|time| time.as_millisecond())
                    })
                })
            })
        }) else {
            continue;
        };
        let ts_raw = ts_ms.to_string();
        let session = ev
            .conversation_id
            .as_deref()
            .filter(|s| !s.is_empty() && *s != "null")
            .map(|s| format!("cursor:{s}"))
            .unwrap_or_else(|| format!("cursor:{ts_raw}"));

        let id = EventId::derive(&[
            "cursor",
            "events",
            &ts_raw,
            model,
            &session,
            &input.unwrap_or(0).to_string(),
            &output.unwrap_or(0).to_string(),
            &cache_read.unwrap_or(0).to_string(),
            &cache_write.unwrap_or(0).to_string(),
        ]);

        events.push(UsageEvent {
            profile_id: None,
            id,
            source: SourceId::Cursor,
            ts: Timestamp::from_ms(ts_ms),
            model: model.to_string(),
            session,
            project: "cursor".into(),
            counters: Counters {
                input_fresh: input,
                cache_read,
                cache_write_5m: cache_write,
                cache_write_1h: None,
                output,
            },
            extras: Extras::default(),
            billing: billing_from_kind(ev.kind.as_deref()),
            confidence: Confidence::Strong,
        });
    }
    Ok(events)
}

fn billing_from_kind(kind: Option<&str>) -> BillingMode {
    match kind.unwrap_or("") {
        "USAGE_EVENT_KIND_USAGE_BASED"
        | "USAGE_EVENT_KIND_ON_DEMAND"
        | "USAGE_EVENT_KIND_USER_API_KEY" => BillingMode::Metered,
        "USAGE_EVENT_KIND_ERRORED_NOT_CHARGED" => BillingMode::Unknown,
        _ if kind
            .map(|k| k.contains("INCLUDED") || k.contains("SUBSCRIPTION"))
            .unwrap_or(false) =>
        {
            BillingMode::Plan
        }
        _ => BillingMode::Plan,
    }
}

fn download_csv(session_token: &str) -> anyhow::Result<String> {
    let client = crate::http::client_builder()
        .timeout(std::time::Duration::from_secs(60))
        .connect_timeout(std::time::Duration::from_secs(10))
        .redirect(reqwest::redirect::Policy::none())
        .user_agent(format!("tokenstat/{}", env!("CARGO_PKG_VERSION")))
        .build()?;

    let resp = client
        .get(CSV_URL)
        .header(
            "Cookie",
            format!("WorkosCursorSessionToken={}", session_token.trim()),
        )
        .header("Referer", "https://cursor.com/settings")
        .send()?;

    if resp.status() == reqwest::StatusCode::TOO_MANY_REQUESTS {
        let retry = resp
            .headers()
            .get("retry-after")
            .and_then(|v| v.to_str().ok())
            .unwrap_or("60");
        anyhow::bail!("Cursor rate limited. Retry after {retry}s.");
    }
    if resp.status() == reqwest::StatusCode::UNAUTHORIZED
        || resp.status() == reqwest::StatusCode::FORBIDDEN
    {
        anyhow::bail!("Cursor session expired. Re-run: tokenstat auth cursor");
    }
    if !resp.status().is_success() {
        anyhow::bail!("Cursor usage export returned {}", resp.status());
    }

    let text = resp.text()?;
    if !text.starts_with("Date,") {
        anyhow::bail!("Cursor usage export was not CSV (session may be wrong)");
    }
    Ok(text)
}

/// Parse the dashboard CSV into normalized events.
///
/// Supports both:
/// - `Date,Model,Input (w/ Cache Write),Input (w/o Cache Write),Cache Read,Output Tokens,...`
/// - `Date,Kind,Model,...` (newer dashboard)
pub fn parse_csv(text: &str) -> anyhow::Result<Vec<UsageEvent>> {
    let mut lines = text.lines();
    let header = lines.next().unwrap_or("");
    let cols: Vec<&str> = header.split(',').map(str::trim).collect();
    if cols.is_empty() || cols[0] != "Date" {
        anyhow::bail!("unexpected Cursor CSV header");
    }

    let idx = |name: &str| cols.iter().position(|c| *c == name);
    let date_i = idx("Date").unwrap_or(0);
    let model_i =
        idx("Model").or_else(|| cols.iter().position(|c| c.eq_ignore_ascii_case("Model")));
    let Some(model_i) = model_i else {
        anyhow::bail!("Cursor CSV missing Model column");
    };
    let with_write_i = idx("Input (w/ Cache Write)");
    let without_write_i = idx("Input (w/o Cache Write)");
    let cache_read_i = idx("Cache Read");
    let output_i = idx("Output Tokens");

    if [with_write_i, without_write_i, cache_read_i, output_i]
        .iter()
        .all(Option::is_none)
    {
        anyhow::bail!("Cursor CSV has no token columns");
    }
    let mut events = Vec::new();
    let mut occurrences = HashMap::<String, usize>::new();
    for line in lines {
        if line.trim().is_empty() {
            continue;
        }
        let fields = split_csv_line(line)?;
        anyhow::ensure!(
            fields.len() == cols.len(),
            "Cursor CSV row has the wrong number of columns"
        );
        let date = fields[date_i].trim();
        let model = fields[model_i].trim();
        if date.is_empty() || model.is_empty() {
            continue;
        }

        let num = |i: Option<usize>| -> anyhow::Result<u64> {
            match i.and_then(|i| fields.get(i)).map(|s| s.trim()) {
                None | Some("") => Ok(0),
                Some(value) => parse_number(value)
                    .ok_or_else(|| anyhow::anyhow!("Cursor CSV has an invalid token count")),
            }
        };

        let with_write = num(with_write_i)?;
        let without_write = num(without_write_i)?;
        let cache_read = num(cache_read_i)?;
        let output = num(output_i)?;
        let cache_write = with_write.saturating_sub(without_write);
        let input_fresh = without_write;

        if input_fresh == 0 && cache_read == 0 && cache_write == 0 && output == 0 {
            continue;
        }

        let ts_ms =
            date_to_ms(date).ok_or_else(|| anyhow::anyhow!("Cursor CSV has an invalid date"))?;
        let fingerprint = EventId::derive(&[
            "cursor",
            "csv-v2",
            &ts_ms.to_string(),
            model,
            &input_fresh.to_string(),
            &output.to_string(),
            &cache_read.to_string(),
            &cache_write.to_string(),
        ])
        .to_string();
        let occurrence = occurrences.entry(fingerprint.clone()).or_default();
        let id = EventId::derive(&[&fingerprint, &occurrence.to_string()]);
        *occurrence += 1;

        events.push(UsageEvent {
            profile_id: None,
            id,
            source: SourceId::Cursor,
            ts: Timestamp::from_ms(ts_ms),
            model: model.to_string(),
            session: format!("cursor:{date}"),
            project: "cursor".into(),
            counters: Counters {
                input_fresh: Some(input_fresh),
                cache_read: Some(cache_read),
                cache_write_5m: Some(cache_write),
                cache_write_1h: None,
                output: Some(output),
            },
            extras: Extras::default(),
            billing: BillingMode::Plan,
            confidence: Confidence::Strong,
        });
    }
    Ok(events)
}

fn split_csv_line(line: &str) -> anyhow::Result<Vec<String>> {
    let mut out = Vec::new();
    let mut cur = String::new();
    let mut in_quotes = false;
    let mut chars = line.chars().peekable();
    while let Some(c) = chars.next() {
        match c {
            '"' if in_quotes && chars.peek() == Some(&'"') => {
                chars.next();
                cur.push('"');
            }
            '"' => in_quotes = !in_quotes,
            ',' if !in_quotes => out.push(std::mem::take(&mut cur)),
            _ => cur.push(c),
        }
    }
    anyhow::ensure!(!in_quotes, "Cursor CSV has an unterminated quoted field");
    out.push(cur);
    Ok(out)
}

fn parse_number(s: &str) -> Option<u64> {
    let value = s.trim();
    let groups: Vec<_> = value.split(',').collect();
    if groups.is_empty()
        || groups
            .iter()
            .any(|g| g.is_empty() || !g.bytes().all(|c| c.is_ascii_digit()))
    {
        return None;
    }
    if groups.len() > 1 && (groups[0].len() > 3 || groups[1..].iter().any(|g| g.len() != 3)) {
        return None;
    }
    groups.concat().parse().ok()
}

fn date_to_ms(date: &str) -> Option<i64> {
    if let Ok(timestamp) = date.parse::<jiff::Timestamp>() {
        return Some(timestamp.as_millisecond());
    }
    if let Ok(datetime) = date.parse::<jiff::civil::DateTime>() {
        return Some(
            datetime
                .to_zoned_datetime(jiff::tz::TimeZone::UTC)
                .ok()?
                .timestamp()
                .as_millisecond(),
        );
    }
    let day = date.parse::<jiff::civil::Date>().ok()?;
    Some(
        day.at(12, 0, 0, 0)
            .to_zoned_datetime(jiff::tz::TimeZone::UTC)
            .ok()?
            .timestamp()
            .as_millisecond(),
    )
}

#[derive(Default, serde::Serialize, serde::Deserialize)]
struct CsvAliases {
    /// Legacy archive rows have no account provenance. Claim each at most
    /// once, never erase it, and remember the exact new-id to old-id mapping.
    claims: BTreeMap<String, String>,
    aliases: BTreeMap<String, String>,
}

fn event_id_from_hex(hex: &str) -> Option<EventId> {
    if hex.len() != 32 {
        return None;
    }
    let mut bytes = [0; 16];
    for (i, byte) in bytes.iter_mut().enumerate() {
        *byte = u8::from_str_radix(hex.get(i * 2..i * 2 + 2)?, 16).ok()?;
    }
    Some(EventId(bytes))
}

fn csv_row_key(session: &str, model: &str, counters: &Counters) -> String {
    EventId::derive(&[
        session,
        model,
        &counters.input_fresh.unwrap_or(0).to_string(),
        &counters.output.unwrap_or(0).to_string(),
        &counters.cache_read.unwrap_or(0).to_string(),
        &counters.cache_write_5m.unwrap_or(0).to_string(),
    ])
    .to_string()
}

fn reuse_archived_csv_ids(
    store: &Store,
    account: &str,
    events: &mut [UsageEvent],
) -> anyhow::Result<()> {
    const KEY: &str = "cursor.csv.v2.aliases";
    let mut aliases: CsvAliases = store
        .meta(KEY)?
        .map(|raw| serde_json::from_str(&raw))
        .transpose()?
        .unwrap_or_default();
    let archived = store.events(&tokenstat_core::Query {
        project: Some("cursor".into()),
        ..Default::default()
    })?;
    let existing: HashSet<_> = archived.iter().map(|row| row.id.clone()).collect();
    let mut legacy = HashMap::<String, Vec<String>>::new();
    for row in &archived {
        if row.source != "cursor" || aliases.claims.contains_key(&row.id) {
            continue;
        }
        // JSON requests use conversation IDs or epoch milliseconds as session.
        // Old CSV sessions retained the original date, even though their stored
        // timestamp discarded its time. Do not merge CSV with JSON guesses.
        let Some(date) = row.session.strip_prefix("cursor:") else {
            continue;
        };
        if date_to_ms(date).is_none() {
            continue;
        }
        let json_id = EventId::derive(&[
            "cursor",
            "events",
            &row.ts_ms.to_string(),
            &row.model,
            &row.session,
            &row.counters.input_fresh.unwrap_or(0).to_string(),
            &row.counters.output.unwrap_or(0).to_string(),
            &row.counters.cache_read.unwrap_or(0).to_string(),
            &row.counters.cache_write_5m.unwrap_or(0).to_string(),
        ]);
        if json_id.to_string() == row.id {
            continue;
        }
        let key = csv_row_key(&row.session, &row.model, &row.counters);
        legacy.entry(key).or_default().push(row.id.clone());
    }
    for candidates in legacy.values_mut() {
        candidates.sort();
    }
    for event in events {
        let canonical = EventId::derive(&["cursor", "csv-account", account, &event.id.to_string()]);
        let canonical_text = canonical.to_string();
        event.id = canonical;
        if let Some(old) = aliases
            .aliases
            .get(&canonical_text)
            .and_then(|id| event_id_from_hex(id))
        {
            event.id = old;
        } else if !existing.contains(&canonical_text) {
            let key = csv_row_key(&event.session, &event.model, &event.counters);
            if let Some(old) = legacy.get_mut(&key).and_then(Vec::pop)
                && let Some(id) = event_id_from_hex(&old)
            {
                event.id = id;
                aliases.claims.insert(old.clone(), account.into());
                aliases.aliases.insert(canonical_text, old);
            }
        }
        event.session = format!("cursor:csv:{account}:{}", event.session);
    }
    store.set_meta(KEY, &serde_json::to_string(&aliases)?)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    #[ignore = "read-only live Cursor usage diagnostic; requires a signed-in Cursor"]
    fn cursor_live_usage_schema_diagnostic() {
        // Unit-test executables cannot use the quiet Keychain helper. A
        // caller must provide a session explicitly; never report a skipped
        // diagnostic as a successful live check.
        let token = match creds::cursor_token().expect("could not inspect Cursor sign-in") {
            CursorToken::Token(token, _) => token,
            _ => panic!(
                "No readable Cursor session. Test executables cannot access Keychain; provide TOKENSTAT_CURSOR_SESSION securely."
            ),
        };
        assert!(
            looks_like_jwt(&token),
            "This diagnostic requires Cursor's bearer session"
        );
        let raw = download_events_json(&token).expect("Cursor event fetch failed");
        let root: EventsResponse = serde_json::from_str(&raw).unwrap();
        let total = root.usage_events_display.len();
        let token_rows = root
            .usage_events_display
            .iter()
            .filter(|row| row.get("tokenUsage").is_some_and(|value| value.is_object()))
            .count();
        let parsed = parse_events_json(&raw)
            .expect("Cursor usage records could not be parsed")
            .len();
        eprintln!(
            "Cursor event rows: {total}; rows with token usage: {token_rows}; parsed: {parsed}"
        );
    }

    const HEADER: &str =
        "Date,Model,Input (w/ Cache Write),Input (w/o Cache Write),Cache Read,Output Tokens\n";

    #[test]
    fn csv_identity_survives_reorder_and_prepend_and_preserves_equal_requests() {
        let a = "2026-07-20T01:02:03Z,gpt-4o,100,80,50,20\n";
        let b = "2026-07-21T01:02:03Z,gpt-4o,120,80,50,20\n";
        let before = parse_csv(&format!("{HEADER}{a}{a}{b}")).unwrap();
        let after = parse_csv(&format!("{HEADER}2026-07-22,gpt-4o,5,5,0,1\n{b}{a}{a}")).unwrap();
        assert_eq!(before[0].id, after[2].id);
        assert_eq!(before[1].id, after[3].id);
        assert_eq!(before[2].id, after[1].id);
        assert_ne!(before[0].id, before[1].id);
        assert_ne!(before[0].ts.utc_ms, date_to_ms("2026-07-20").unwrap());
    }

    #[test]
    fn csv_parsing_preserves_times_quotes_and_rejects_bad_numbers() {
        assert_eq!(
            date_to_ms("2026-07-20T01:02:03+02:00"),
            date_to_ms("2026-07-19T23:02:03Z")
        );
        assert_eq!(
            date_to_ms("2026-07-20 01:02:03"),
            date_to_ms("2026-07-20T01:02:03Z")
        );
        assert_eq!(date_to_ms("2026-07-20junk"), None);
        assert_eq!(parse_number("1,234,567"), Some(1_234_567));
        for bad in ["-1", "1.5", "1e3", "1,23", "12 junk", ",123", "1,"] {
            assert_eq!(parse_number(bad), None, "{bad}");
        }
        assert_eq!(
            split_csv_line(r#""model ""quoted""",12"#).unwrap(),
            vec!["model \"quoted\"", "12"]
        );
        assert!(parse_csv(&format!("{HEADER}bad-date,gpt,100,80,0,20\n")).is_err());
        assert!(parse_csv(&format!("{HEADER}2026-07-20,gpt,-100,80,0,20\n")).is_err());
        assert!(parse_events_json("{}").is_err());
    }

    #[test]
    fn legacy_csv_reuses_ids_without_deleting_other_history_or_accounts() {
        let tz = jiff::tz::TimeZone::UTC;
        let mut store = Store::open_in_memory().unwrap();
        let csv = format!("{HEADER}2026-07-20T01:02:03Z,gpt-4o,100,80,50,20\n");
        let mut old = parse_csv(&csv).unwrap().remove(0);
        old.id = EventId::derive(&[
            "cursor",
            "2026-07-20T01:02:03Z",
            "gpt-4o",
            "7",
            "80",
            "20",
            "50",
        ]);
        old.ts = Timestamp::from_ms(date_to_ms("2026-07-20").unwrap());
        store.insert_events(&[old.clone()], &tz).unwrap();
        let mut imported = parse_csv(&csv).unwrap();
        reuse_archived_csv_ids(&store, "account-a", &mut imported).unwrap();
        assert_eq!(imported[0].id, old.id);
        store.insert_events(&imported, &tz).unwrap();
        assert_eq!(store.events(&Default::default()).unwrap().len(), 1);
        let mut repeated = parse_csv(&csv).unwrap();
        reuse_archived_csv_ids(&store, "account-a", &mut repeated).unwrap();
        assert_eq!(repeated[0].id, old.id);
        let mut other_account = parse_csv(&csv).unwrap();
        reuse_archived_csv_ids(&store, "account-b", &mut other_account).unwrap();
        assert_ne!(other_account[0].id, old.id);
        store.insert_events(&other_account, &tz).unwrap();
        assert_eq!(store.events(&Default::default()).unwrap().len(), 2);
    }

    #[test]
    fn parses_classic_cursor_csv() {
        let csv = "\
Date,Model,Input (w/ Cache Write),Input (w/o Cache Write),Cache Read,Output Tokens
2026-07-20,gpt-4o,100,80,50,20
";
        let ev = parse_csv(csv).unwrap();
        assert_eq!(ev.len(), 1);
        assert_eq!(ev[0].source, SourceId::Cursor);
        assert_eq!(ev[0].model, "gpt-4o");
        assert_eq!(ev[0].counters.input_fresh, Some(80));
        assert_eq!(ev[0].counters.cache_write_5m, Some(20));
        assert_eq!(ev[0].counters.cache_read, Some(50));
        assert_eq!(ev[0].counters.output, Some(20));
    }

    #[test]
    fn parses_dashboard_events_json() {
        let raw = r#"{
          "totalUsageEventsCount": 1,
          "usageEventsDisplay": [{
            "timestamp": "1785264223155",
            "model": "cursor-grok-4.5-high-fast",
            "kind": "USAGE_EVENT_KIND_INCLUDED_IN_PRO",
            "isTokenBasedCall": true,
            "conversationId": "abc",
            "tokenUsage": {
              "inputTokens": 100,
              "outputTokens": 20,
              "cacheReadTokens": 500,
              "cacheWriteTokens": 50
            }
          }]
        }"#;
        let ev = parse_events_json(raw).unwrap();
        assert_eq!(ev.len(), 1);
        assert_eq!(ev[0].model, "cursor-grok-4.5-high-fast");
        assert_eq!(ev[0].counters.input_fresh, Some(100));
        assert_eq!(ev[0].counters.output, Some(20));
        assert_eq!(ev[0].counters.cache_read, Some(500));
        assert_eq!(ev[0].counters.cache_write_5m, Some(50));
        assert_eq!(ev[0].billing, BillingMode::Plan);
        assert_eq!(ev[0].ts.utc_ms, 1785264223155);
    }

    #[test]
    fn cursor_accepts_string_counts_and_request_based_usage_without_losing_other_rows() {
        let raw = r#"{"totalUsageEventsCount":"3","usageEventsDisplay":[
            {"timestamp":1785264223155,"model":"model-a","isTokenBasedCall":false,
             "tokenUsage":{"inputTokens":"100","outputTokens":"20","cacheReadTokens":"500"}},
            {"timestamp":"not-a-time","tokenUsage":{"inputTokens":42}},
            {"timestamp":"2026-07-28T00:00:00Z","model":"model-b","tokenUsage":{"inputTokens":7}}
        ]}"#;
        let rows = parse_events_json(raw).unwrap();
        assert_eq!(rows.len(), 2);
        assert_eq!(rows[0].counters.input_fresh, Some(100));
        assert_eq!(rows[0].counters.cache_read, Some(500));
        assert_eq!(rows[0].counters.cache_write_5m, None);
        assert_eq!(rows[1].counters.input_fresh, Some(7));
    }

    #[test]
    fn jwt_heuristic_distinguishes_cookie_sessions() {
        assert!(looks_like_jwt("aaa.bbb.ccc"));
        assert!(!looks_like_jwt("user_01ABC%3A%3AeyJhbGciOiJ"));
        assert!(!looks_like_jwt("user_01ABC::eyJhbGciOiJ"));
    }

    #[test]
    fn parses_nested_summary_windows() {
        let summary = serde_json::json!({
            "plan": "Pro",
            "includedUsage": {
                "fiveHour": {"usagePercent": 42.0, "resetInSec": 60},
                "weekly": {"usagePercent": 12.5, "resetInSec": 3600}
            }
        });
        let observed = 1_000_000;
        let windows: Vec<_> = [
            (
                "5-hour",
                ["rolling5h", "fiveHour", "five_hour", "5h"].as_slice(),
            ),
            (
                "weekly",
                ["weekly", "sevenDay", "seven_day", "7d"].as_slice(),
            ),
        ]
        .into_iter()
        .filter_map(|(label, keys)| {
            let value = find_named_object(&summary, keys)?;
            let percent = number(value, &["usagePercent", "usedPercent", "percentUsed"])?;
            Some(UsageWindow {
                label: label.to_string(),
                scope: None,
                percent,
                resets_at_ms: reset_at_ms(value, observed),
                severity: LimitSeverity::from_percent(percent),
            })
        })
        .collect();
        assert_eq!(windows.len(), 2);
        assert_eq!(windows[0].resets_at_ms, Some(1_060_000));
        assert_eq!(string_value(&summary, &["plan"]), Some("Pro".to_string()));
    }

    #[test]
    fn a_cached_plan_belongs_to_one_account() {
        let token = "header.eyJzdWIiOiJ1c2VyLTEifQ.signature";
        let account = account_key(token);
        assert_eq!(account, account_key("other.eyJzdWIiOiJ1c2VyLTEifQ.sig"));
        assert_ne!(
            account,
            account_key("header.eyJzdWIiOiJ1c2VyLTIifQ.signature")
        );
        let record = serde_json::json!({
            "account": account,
            "plan": "Plus",
            "period": "weekly",
            "isMerged": true
        })
        .to_string();
        assert_eq!(
            cached_plan_info_for(&record, &account),
            Some(PlanInfo {
                plan: Some("Plus".to_string()),
                period: Some("weekly".to_string()),
                is_merged: true,
            })
        );
        assert_eq!(cached_plan_info_for(&record, "someone-else"), None);
        assert!(!record.contains("signature"));
    }

    #[test]
    fn reads_plan_period_and_merged_flag_from_plan_info() {
        let legacy = serde_json::json!({
            "planInfo": {"planName": "Pro", "price": "$20/mo"},
            "nextUpgrade": {"name": "Pro+"}
        });
        assert_eq!(
            plan_info_from(&legacy),
            Some(PlanInfo {
                plan: Some("Pro".to_string()),
                period: None,
                is_merged: false,
            })
        );
        let merged = serde_json::json!({
            "planInfo": {
                "planName": "Plus",
                "includedUsagePeriod": "INCLUDED_USAGE_PERIOD_WEEKLY",
                "includedUsageResetsAt": "1796925756229"
            },
            "isMerged": true
        });
        assert_eq!(
            plan_info_from(&merged),
            Some(PlanInfo {
                plan: Some("Plus".to_string()),
                period: Some("weekly".to_string()),
                is_merged: true,
            })
        );
        assert_eq!(plan_info_from(&serde_json::json!({"planInfo": {}})), None);
    }

    #[test]
    fn parses_cursor_billing_cycle_and_weekly_merged_summary() {
        let summary = serde_json::json!({
            "billingCycleEnd": "1787650795000",
            "planUsage": {"autoPercentUsed": 100, "apiPercentUsed": 100}
        });
        let (legacy_windows, legacy_plan) = parse_period_usage(&summary, None, 1_000);
        assert_eq!(legacy_windows.len(), 1);
        assert_eq!(legacy_windows[0].label, "billing cycle");
        assert_eq!(legacy_windows[0].percent, 100.0);
        assert_eq!(legacy_windows[0].resets_at_ms, Some(1787650795000));
        assert_eq!(legacy_plan, None);

        let merged_info = PlanInfo {
            plan: Some("Plus".to_string()),
            period: Some("weekly".to_string()),
            is_merged: true,
        };
        let (merged_windows, merged_plan) = parse_period_usage(&summary, Some(&merged_info), 1_000);
        assert_eq!(merged_windows.len(), 1);
        assert_eq!(merged_windows[0].label, "weekly");
        assert_eq!(merged_plan.as_deref(), Some("Plus"));
    }
}
