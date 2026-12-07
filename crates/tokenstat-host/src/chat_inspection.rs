// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
//! Allowlisted, bounded chat metadata. Never copy server commands, URLs,
//! environment, credentials, tool arguments or schema bodies to the inspector.
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::collections::BTreeMap;
use std::io::Read;
use std::path::{Path, PathBuf};

const ITEMS: usize = 2048;
const SERVERS: usize = 64;
const SERVER_TOOLS: usize = 256;

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub(crate) struct Snapshot {
    pub activity: crate::chat_activity::Activity,
    /// Internal durable identity, never exposed by the inspection response.
    pub session_id: Option<String>,
    pub model: Option<String>,
    pub context_used: Option<u64>,
    pub context_window: Option<u64>,
    pub context_window_inherited: bool,
    pub context_source: Option<String>,
    pub context_history: Vec<ContextPoint>,
    pub context_breakdown: Option<PromptBreakdown>,
    pub tools: Option<Vec<String>>,
    pub used_tools: Vec<String>,
    pub mcp_servers: Vec<Server>,
    pub mcp_reported: bool,
    pub inventory_partial: bool,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(crate) struct PromptBreakdown {
    pub input: u64,
    pub cache_read: u64,
    pub cache_write: u64,
}

fn prompt_breakdown(usage: &Value, separate: bool) -> Option<PromptBreakdown> {
    let total = count(usage, &["input_tokens", "inputTokens", "input"])?;
    let read = count(
        usage,
        &[
            "cache_read_input_tokens",
            "cache_read_tokens",
            "cached_input_tokens",
            "cacheReadTokens",
            "cachedInputTokens",
        ],
    )
    .or_else(|| usage.pointer("/cache/read").and_then(Value::as_u64))
    .unwrap_or(0);
    let write = count(
        usage,
        &[
            "cache_creation_input_tokens",
            "cache_write_input_tokens",
            "cache_write_tokens",
            "cacheWriteTokens",
        ],
    )
    .or_else(|| usage.pointer("/cache/write").and_then(Value::as_u64))
    .unwrap_or(0);
    Some(PromptBreakdown {
        input: if separate {
            total
        } else {
            total.checked_sub(read)?.checked_sub(write)?
        },
        cache_read: read,
        cache_write: write,
    })
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(crate) struct ContextPoint {
    pub tokens: u64,
    pub at_ms: i64,
}

pub(crate) struct Launch {
    pub backend: String,
    pub requested_model: Option<String>,
    pub revision: u64,
    pub maintenance: bool,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(crate) struct Server {
    pub name: String,
    pub status: String,
    pub source: String,
    pub tools: Option<Vec<String>>,
}

fn name(value: &str) -> Option<String> {
    let value = value.trim();
    if value.is_empty() || value.chars().any(char::is_control) {
        return None;
    }
    let mut end = value.len().min(160);
    while !value.is_char_boundary(end) {
        end -= 1;
    }
    Some(value[..end].to_owned())
}

fn names(value: &Value) -> Option<Vec<String>> {
    let mut names: Vec<_> = if let Some(items) = value.as_array() {
        items
            .iter()
            .filter_map(|item| item.as_str().or_else(|| item["name"].as_str()))
            .filter_map(name)
            .take(ITEMS)
            .collect()
    } else {
        let items = value.as_object()?;
        items
            .keys()
            .filter_map(|key| name(key))
            .take(ITEMS)
            .collect()
    };
    names.sort();
    names.dedup();
    Some(names)
}

fn server_names(value: &Value) -> Option<Vec<String>> {
    names(value).map(|mut names| {
        names.truncate(SERVER_TOOLS);
        names
    })
}

fn oversized(value: &Value, limit: usize) -> bool {
    value
        .as_array()
        .map(Vec::len)
        .or_else(|| value.as_object().map(serde_json::Map::len))
        .is_some_and(|count| count > limit)
}

fn count(value: &Value, keys: &[&str]) -> Option<u64> {
    keys.iter().find_map(|key| value[*key].as_u64())
}

fn prompt_tokens(usage: &Value, cache_is_separate: bool) -> Option<u64> {
    let input = count(usage, &["input_tokens", "inputTokens", "input"])?;
    if !cache_is_separate {
        return Some(input);
    }
    input
        .checked_add(
            count(
                usage,
                &[
                    "cache_read_input_tokens",
                    "cache_read_tokens",
                    "cached_input_tokens",
                    "cacheReadTokens",
                    "cachedInputTokens",
                ],
            )
            .or_else(|| usage.pointer("/cache/read").and_then(Value::as_u64))
            .unwrap_or(0),
        )?
        .checked_add(
            count(
                usage,
                &[
                    "cache_creation_input_tokens",
                    "cache_write_input_tokens",
                    "cache_write_tokens",
                    "cacheWriteTokens",
                ],
            )
            .or_else(|| usage.pointer("/cache/write").and_then(Value::as_u64))
            .unwrap_or(0),
        )
}

impl Snapshot {
    /// Called only on complete protocol records, never on text/tool payloads.
    pub fn observe(&mut self, backend: &str, value: &Value) -> bool {
        let activity_changed = self.activity.observe(backend, value);
        let kind = value["type"].as_str().unwrap_or("");
        let init = kind == "system" && value["subtype"] == "init";
        let muse_model = backend == "muse"
            && value["payload_type"] == "runtime.session"
            && value
                .pointer("/payload/event/kind")
                .is_some_and(|v| v == "model_completed");
        let agy_init = backend == "agy" && value["event"] == "init";
        let grok_tools = backend == "grok" && kind == "available_commands";
        let agy_usage = (backend == "agy"
            && value["event"] == "step_update"
            && value
                .pointer("/step_update/step_type")
                .and_then(Value::as_str)
                == Some("agent_response")
            && self.session_id.as_deref().is_none_or(|root| {
                value
                    .pointer("/step_update/conversation_id")
                    .and_then(Value::as_str)
                    .is_none_or(|cid| cid == root)
            }))
        .then(|| {
            value
                .pointer("/step_update/usage")
                .filter(|usage| usage.is_object())
        })
        .flatten();

        let usage = match (backend, kind) {
            ("claude", "assistant") | ("cursor", "assistant") => value.pointer("/message/usage"),
            ("grok", "usage") => Some(value.get("usage").unwrap_or(value)),
            ("opencode" | "opencode2", "step_finish") => value.pointer("/part/tokens"),
            _ => agy_usage,
        };
        let relevant = init
            || muse_model
            || agy_init
            || grok_tools
            || matches!(kind, "tokenstat.context" | "tokenstat.mcp")
            || usage.is_some()
            || (backend == "claude" && kind == "result");
        if !relevant {
            return activity_changed;
        }
        let previous = self.clone();
        if grok_tools && let Some(tools) = names(&value["tools"]) {
            self.inventory_partial |= oversized(&value["tools"], ITEMS);
            self.tools = Some(tools);
        }
        if init {
            self.model = value["model"].as_str().and_then(name);
            self.tools = names(&value["tools"]);
            self.inventory_partial |= oversized(&value["tools"], ITEMS)
                || oversized(&value["mcp_servers"], SERVERS)
                || value["mcp_servers"].as_array().is_some_and(|servers| {
                    servers
                        .iter()
                        .take(SERVERS)
                        .any(|s| oversized(&s["tools"], SERVER_TOOLS))
                });
            if let Some(servers) = value["mcp_servers"].as_array() {
                self.mcp_reported = true;
                self.mcp_servers = servers
                    .iter()
                    .take(SERVERS)
                    .filter_map(|server| {
                        Some(Server {
                            name: name(server["name"].as_str()?)?,
                            status: status(server["status"].as_str()),
                            source: "agent".into(),
                            tools: server_names(&server["tools"]),
                        })
                    })
                    .collect();
            }
        }
        if muse_model && let Some(event) = value.pointer("/payload/event") {
            self.model = event["model"]
                .as_str()
                .and_then(name)
                .or_else(|| self.model.clone());

            if let Some(used) = prompt_tokens(&event["usage"], false) {
                self.context_used = Some(used);
                self.context_breakdown = prompt_breakdown(&event["usage"], false);
                self.context_source = Some("lastInput".into());
            }
        }
        if agy_init {
            self.model = value
                .pointer("/init/model")
                .and_then(Value::as_str)
                .and_then(name);
            if let Some(tools) = value.pointer("/init/tools") {
                self.inventory_partial |= oversized(tools, ITEMS);
                self.tools = names(tools);
            }
        }
        if kind == "tokenstat.context" {
            if let Some(model) = value["model"].as_str().and_then(name) {
                self.model = Some(model);
            }
            if let Some(used) = value["contextUsed"].as_u64() {
                self.context_used = Some(used);
                self.context_source = Some("agent".into());
                self.context_breakdown = serde_json::from_value(value["contextBreakdown"].clone())
                    .ok()
                    .filter(|b: &PromptBreakdown| {
                        b.input
                            .checked_add(b.cache_read)
                            .and_then(|sum| sum.checked_add(b.cache_write))
                            == Some(used)
                    });
            }
            if let Some(window) = value["contextWindow"].as_u64().filter(|n| *n > 0) {
                self.context_window = Some(window);
            }
        }
        if kind == "tokenstat.mcp"
            && let Some(servers) = value["servers"].as_array()
        {
            self.mcp_reported = true;
            self.inventory_partial |= value["inventoryPartial"] == true || servers.len() > SERVERS;
            for server in servers.iter().take(SERVERS) {
                self.inventory_partial |= oversized(&server["tools"], SERVER_TOOLS);
                let Some(server_name) = server["name"].as_str().and_then(name) else {
                    continue;
                };
                let entry = Server {
                    name: server_name.clone(),
                    status: status(server["runtimeStatus"].as_str()),
                    source: "agent".into(),
                    tools: server_names(&server["tools"]),
                };
                if let Some(old) = self.mcp_servers.iter_mut().find(|s| s.name == server_name) {
                    let tools = entry.tools.or_else(|| old.tools.clone());
                    *old = Server { tools, ..entry };
                } else if self.mcp_servers.len() < SERVERS {
                    self.mcp_servers.push(entry);
                } else {
                    self.inventory_partial = true;
                }
            }
        }
        if let Some(usage) = usage
            && let Some(used) = prompt_tokens(
                usage,
                matches!(
                    backend,
                    "claude" | "cursor" | "grok" | "opencode" | "opencode2" | "agy"
                ),
            )
        {
            self.context_used = Some(used);
            self.context_source = Some("lastInput".into());
            self.context_breakdown = prompt_breakdown(
                usage,
                matches!(
                    backend,
                    "claude" | "cursor" | "grok" | "opencode" | "opencode2" | "agy"
                ),
            );
        }
        if backend == "claude"
            && kind == "result"
            && let Some(models) = value["modelUsage"].as_object()
        {
            let selected = self
                .model
                .as_ref()
                .and_then(|model| models.get(model))
                .or_else(|| {
                    (models.len() == 1)
                        .then(|| models.values().next())
                        .flatten()
                });
            if let Some(window) = selected
                .and_then(|v| v["contextWindow"].as_u64())
                .filter(|n| *n > 0)
            {
                self.context_window = Some(window);
            }
        }
        activity_changed || *self != previous
    }

    pub fn used_tool(&mut self, tool: &str) -> bool {
        let Some(tool) = name(tool) else {
            return false;
        };
        if self.used_tools.contains(&tool) {
            return false;
        }
        if self.used_tools.len() >= ITEMS {
            return !std::mem::replace(&mut self.inventory_partial, true);
        }
        self.used_tools.push(tool);
        true
    }
}

fn status(value: Option<&str>) -> String {
    match value {
        Some(
            "connected"
            | "starting"
            | "failed"
            | "disabled"
            | "cancelled"
            | "notStarted"
            | "authenticationRequired",
        ) => value.unwrap(),
        Some("needs-auth") => "authenticationRequired",

        _ => "unknown",
    }
    .into()
}

#[derive(Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(crate) struct Stored {
    pub backend: String,
    pub requested_model: Option<String>,
    pub run_revision: u64,
    pub observed_at_ms: i64,
    pub snapshot: Snapshot,
    #[serde(default)]
    pub last_window: Option<ReportedWindow>,
}

#[derive(Clone, Serialize, Deserialize)]
pub(crate) struct ReportedWindow {
    pub model: String,
    pub tokens: u64,
}

fn read(path: &Path) -> Option<String> {
    let mut options = std::fs::OpenOptions::new();
    options.read(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        options.custom_flags(libc::O_NONBLOCK);
    }
    let file = options.open(path).ok()?;
    let meta = file.metadata().ok()?;
    if !meta.is_file() || meta.len() > 8 * 1024 * 1024 {
        return None;
    }
    let mut text = String::new();
    file.take(8 * 1024 * 1024 + 1)
        .read_to_string(&mut text)
        .ok()?;
    (text.len() <= 8 * 1024 * 1024).then_some(text)
}

pub(crate) fn load(path: &Path) -> Option<Stored> {
    serde_json::from_str(&read(path)?).ok()
}

pub(crate) fn configured(
    backend: &str,
    home: &Path,
    cwd: &Path,
    codex_home: Option<PathBuf>,
    config_home: Option<PathBuf>,
) -> (Vec<Server>, bool) {
    let config = config_home
        .filter(|p| p.is_absolute())
        .unwrap_or_else(|| home.join(".config"));
    let paths = match backend {
        "claude" => vec![home.join(".claude.json"), cwd.join(".mcp.json")],
        "codex" => vec![
            codex_home
                .filter(|p| p.is_absolute())
                .unwrap_or_else(|| home.join(".codex"))
                .join("config.toml"),
            cwd.join(".codex/config.toml"),
        ],
        "cursor" => vec![home.join(".cursor/mcp.json"), cwd.join(".cursor/mcp.json")],
        "grok" => vec![
            home.join(".grok/config.toml"),
            cwd.join(".grok/config.toml"),
        ],
        "muse" => vec![config.join("muse/mcp.json")],
        "opencode" | "opencode2" => vec![
            config.join("opencode/opencode.json"),
            config.join("opencode/opencode.jsonc"),
            cwd.join("opencode.json"),
            cwd.join("opencode.jsonc"),
        ],
        "agy" => vec![
            home.join(".gemini/config/mcp_config.json"),
            cwd.join(".agents/mcp_config.json"),
        ],
        _ => vec![],
    };
    let mut servers = BTreeMap::new();
    let mut partial = false;
    for path in paths {
        let Some(text) = read(&path) else {
            continue;
        };
        if path.extension().is_some_and(|ext| ext == "toml") {
            let Ok(document) = text.parse::<toml_edit::DocumentMut>() else {
                continue;
            };
            if let Some(table) = document
                .get("mcp_servers")
                .and_then(toml_edit::Item::as_table_like)
            {
                partial |= table.len() > ITEMS;
                for (key, entry) in table.iter().take(ITEMS) {
                    let Some(key) = name(key) else {
                        continue;
                    };
                    let disabled =
                        entry.get("enabled").and_then(toml_edit::Item::as_bool) == Some(false);
                    servers.insert(
                        key.clone(),
                        Server {
                            name: key,
                            status: if disabled { "disabled" } else { "configured" }.into(),
                            source: "configuration".into(),
                            tools: None,
                        },
                    );
                }
            }
        } else {
            let Ok(value) =
                serde_json::from_str::<Value>(&crate::harness_config::strip_trailing_commas(
                    &crate::harness_config::strip_jsonc(&text),
                ))
            else {
                continue;
            };
            partial |= add_config(
                &mut servers,
                value.get("mcpServers").or_else(|| value.get("mcp")),
            );
            if backend == "claude" {
                partial |= add_config(
                    &mut servers,
                    value
                        .get("projects")
                        .and_then(|projects| projects.get(cwd.to_string_lossy().as_ref()))
                        .and_then(|project| project.get("mcpServers")),
                );
            }
        }
    }
    partial |= servers.len() > ITEMS;
    (servers.into_values().take(ITEMS).collect(), partial)
}

fn add_config(servers: &mut BTreeMap<String, Server>, value: Option<&Value>) -> bool {
    let Some(entries) = value.and_then(Value::as_object) else {
        return false;
    };
    for (key, entry) in entries.iter().take(ITEMS) {
        let Some(key) = name(key) else {
            continue;
        };
        let disabled = entry == false || entry["enabled"] == false || entry["disabled"] == true;
        servers.insert(
            key.clone(),
            Server {
                name: key,
                status: if disabled { "disabled" } else { "configured" }.into(),
                source: "configuration".into(),
                tools: None,
            },
        );
    }
    entries.len() > ITEMS
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn claude_context_is_last_prompt_with_cache_not_whole_turn() {
        let mut s = Snapshot::default();
        s.observe("claude", &json!({"type":"assistant","message":{"usage":{"input_tokens":10,"cache_read_input_tokens":20,"cache_creation_input_tokens":3}}}));
        s.observe("claude", &json!({"type":"result","usage":{"input_tokens":9000},"modelUsage":{"model":{"contextWindow":200000}}}));
        assert_eq!(s.context_used, Some(33));
        assert_eq!(
            s.context_breakdown,
            Some(PromptBreakdown {
                input: 10,
                cache_read: 20,
                cache_write: 3
            })
        );
        assert_eq!(s.context_window, Some(200000));
        s.observe(
            "claude",
            &json!({"type":"assistant","message":{"usage":{"input_tokens":2}}}),
        );
        assert_eq!(
            s.context_used,
            Some(2),
            "compaction may reduce the footprint"
        );
    }

    #[test]
    fn runtime_inventory_is_allowlisted_and_bounded() {
        let mut s = Snapshot::default();
        s.observe("claude", &json!({"type":"system","subtype":"init","tools":["Read","mcp__godot__scene"],"mcp_servers":[{"name":"godot-mcp","status":"connected","command":"secret","env":{"TOKEN":"secret"}}]}));
        s.observe("codex", &json!({"type":"tokenstat.mcp","servers":[{"name":"tokenstat-mcp","runtimeStatus":"connected","tools":{"usage":{"inputSchema":{"secret":"secret"}}},"url":"secret"}]}));
        assert_eq!(s.mcp_servers.len(), 2);
        assert_eq!(s.mcp_servers[1].tools, Some(vec!["usage".into()]));
        assert!(!serde_json::to_string(&s).unwrap().contains("secret"));
        let many: Vec<_> = (0..ITEMS + 1).map(|i| format!("tool{i}")).collect();
        s.observe(
            "cursor",
            &json!({"type":"system","subtype":"init","tools":many}),
        );
        assert_eq!(s.tools.as_ref().unwrap().len(), ITEMS);
        assert!(
            s.inventory_partial,
            "truncated tools must be labeled partial"
        );
    }

    #[test]
    fn server_detail_caps_keep_the_complete_snapshot_readable() {
        let names: Vec<_> = (0..ITEMS + 1)
            .map(|i| format!("tool-{i:04}-{}", "x".repeat(140)))
            .collect();
        let servers: Vec<_> = (0..SERVERS)
            .map(|i| json!({"name":format!("server-{i}"),"status":"connected","tools":names}))
            .collect();
        let mut snapshot = Snapshot::default();
        snapshot.observe(
            "claude",
            &json!({"type":"system","subtype":"init","tools":names,"mcp_servers":servers}),
        );
        assert_eq!(snapshot.tools.as_ref().unwrap().len(), ITEMS);
        assert!(
            snapshot
                .mcp_servers
                .iter()
                .all(|server| server.tools.as_ref().unwrap().len() == SERVER_TOOLS)
        );
        assert!(snapshot.inventory_partial);
        assert!(serde_json::to_vec(&snapshot).unwrap().len() < 8 * 1024 * 1024);
    }

    #[test]
    fn capped_inventory_stays_explicitly_partial() {
        let mut s = Snapshot::default();
        let servers: Vec<_> = (0..SERVERS + 1)
            .map(|i| json!({"name":format!("server-{i}"),"runtimeStatus":"connected"}))
            .collect();
        s.observe("codex", &json!({"type":"tokenstat.mcp","servers":servers}));
        assert_eq!(s.mcp_servers.len(), SERVERS);
        assert!(s.inventory_partial);
        let mut s = Snapshot::default();
        s.observe(
            "codex",
            &json!({"type":"tokenstat.mcp","servers":[],"inventoryPartial":true}),
        );
        assert!(
            s.inventory_partial,
            "upstream pagination limits survive normalization"
        );
        let root = tempfile::tempdir().unwrap();
        let entries: serde_json::Map<_, _> = (0..ITEMS + 1)
            .map(|i| (format!("server-{i}"), json!({})))
            .collect();
        std::fs::write(
            root.path().join(".mcp.json"),
            json!({"mcpServers":entries}).to_string(),
        )
        .unwrap();
        let (servers, partial) =
            configured("claude", &root.path().join("home"), root.path(), None, None);
        assert_eq!(servers.len(), ITEMS);
        assert!(partial);
    }

    #[test]
    fn adapters_never_treat_arbitrary_tool_output_as_metadata() {
        for backend in [
            "claude",
            "codex",
            "cursor",
            "grok",
            "muse",
            "opencode",
            "opencode2",
            "agy",
            "sh",
        ] {
            let mut s = Snapshot::default();
            assert!(!s.observe(backend, &json!({"type":"tool_result","model":"fake","contextUsed":999,"tools":["fake"],"mcp_servers":[{"name":"fake","status":"connected"}]})));
            assert_eq!(s.context_used, None);
        }
    }

    #[test]
    fn configs_are_backend_scoped_and_never_claim_a_connection() {
        let root = tempfile::tempdir().unwrap();
        let home = root.path().join("home");
        let cwd = root.path().join("project");
        std::fs::create_dir_all(&cwd).unwrap();
        for (backend, path, content) in [
            (
                "claude",
                ".mcp.json",
                r#"{"mcpServers":{"godot-mcp":{"command":"secret"}}}"#,
            ),
            (
                "codex",
                ".codex/config.toml",
                "[mcp_servers.codex-only]\nenabled = false\ncommand = 'secret'",
            ),
            (
                "cursor",
                ".cursor/mcp.json",
                r#"{"mcpServers":{"cursor-only":{}}}"#,
            ),
            (
                "grok",
                ".grok/config.toml",
                "[mcp_servers.grok-only]\ncommand = 'secret'",
            ),
            (
                "opencode",
                "opencode.jsonc",
                "{/*comment*/\"mcp\":{\"oc-only\":{\"enabled\":true,},},}",
            ),
            (
                "agy",
                ".agents/mcp_config.json",
                r#"{"mcpServers":{"agy-only":{}}}"#,
            ),
        ] {
            let path = cwd.join(path);
            std::fs::create_dir_all(path.parent().unwrap()).unwrap();
            std::fs::write(path, content).unwrap();
            let (servers, partial) = configured(backend, &home, &cwd, None, None);
            assert!(!partial);
            assert_eq!(servers.len(), 1, "{backend}");
            assert_ne!(servers[0].status, "connected");
            assert!(!serde_json::to_string(&servers).unwrap().contains("secret"));
        }
        let muse = home.join(".config/muse");
        std::fs::create_dir_all(&muse).unwrap();
        std::fs::write(muse.join("mcp.json"), r#"{"mcpServers":{"muse-only":{}}}"#).unwrap();
        assert_eq!(
            configured("muse", &home, &cwd, None, None).0[0].name,
            "muse-only"
        );
        assert!(configured("sh", &home, &cwd, None, None).0.is_empty());
        assert_eq!(configured("opencode2", &home, &cwd, None, None).0.len(), 1);
    }

    #[test]
    fn configured_servers_respect_custom_launch_roots() {
        let root = tempfile::tempdir().unwrap();
        let home = root.path().join("home");
        let config = root.path().join("custom-xdg");
        let codex = root.path().join("custom-codex");
        let cwd = root.path().join("project");
        std::fs::create_dir_all(config.join("muse")).unwrap();
        std::fs::create_dir_all(&codex).unwrap();
        std::fs::create_dir_all(&cwd).unwrap();
        std::fs::write(
            config.join("muse/mcp.json"),
            r#"{"mcpServers":{"custom-muse":{}}}"#,
        )
        .unwrap();
        std::fs::write(
            codex.join("config.toml"),
            "[mcp_servers.custom-codex]\ncommand = 'private'",
        )
        .unwrap();
        assert_eq!(
            configured("muse", &home, &cwd, None, Some(config)).0[0].name,
            "custom-muse"
        );
        assert_eq!(
            configured("codex", &home, &cwd, Some(codex), None).0[0].name,
            "custom-codex"
        );
    }

    #[test]
    fn muse_opencode_and_grok_preserve_the_latest_prompt_footprint() {
        let mut muse = Snapshot::default();
        muse.observe("muse", &json!({"payload_type":"runtime.session","payload":{"event":{"kind":"model_completed","model":"muse-spark-1.2","usage":{"input_tokens":100,"cache_read_tokens":80}}}}));
        assert_eq!(muse.context_used, Some(100), "cache already included");
        muse.observe("muse", &json!({"payload_type":"subagent.control.runtime_observed","payload":{"record":{"usage":{"input_tokens":9000}}}}));
        assert_eq!(
            muse.context_used,
            Some(100),
            "child usage is not the parent context"
        );
        for backend in ["opencode", "opencode2"] {
            let mut oc = Snapshot::default();
            oc.observe(backend, &json!({"type":"step_finish","part":{"tokens":{"input":10,"cache":{"read":20,"write":3}}}}));
            assert_eq!(oc.context_used, Some(33), "{backend}");
        }
        let mut grok = Snapshot::default();
        grok.observe(
            "grok",
            &json!({"type":"usage","input_tokens":44,"cache_read_input_tokens":30}),
        );
        assert_eq!(grok.context_used, Some(74));
    }

    #[test]
    fn inclusive_prompt_breakdowns_preserve_cache_aliases_used_by_usage_events() {
        for (read_key, write_key) in [
            ("cached_input_tokens", "cache_write_input_tokens"),
            ("cachedInputTokens", "cacheWriteTokens"),
        ] {
            let mut usage = json!({"input_tokens":100,"output_tokens":3});
            usage[read_key] = json!(70);
            usage[write_key] = json!(10);
            assert_eq!(
                prompt_breakdown(&usage, false),
                Some(PromptBreakdown {
                    input: 20,
                    cache_read: 70,
                    cache_write: 10,
                })
            );
        }
    }

    #[test]
    fn grok_and_cursor_keep_disjoint_prompt_buckets_separate() {
        let mut grok = Snapshot::default();
        grok.observe(
            "grok",
            &json!({"type":"usage","usage":{
                "input_tokens":7210,"cache_read_input_tokens":41000,
                "cache_creation_input_tokens":50,"output_tokens":3
            }}),
        );
        assert_eq!(grok.context_used, Some(48_260));
        assert_eq!(
            grok.context_breakdown,
            Some(PromptBreakdown {
                input: 7210,
                cache_read: 41000,
                cache_write: 50
            })
        );

        let mut cursor = Snapshot::default();
        cursor.observe(
            "cursor",
            &json!({"type":"assistant","message":{"usage":{
                "inputTokens":25665,"cacheReadTokens":43392,"cacheWriteTokens":0
            }}}),
        );
        assert_eq!(cursor.context_used, Some(69_057));
        assert_eq!(
            cursor.context_breakdown,
            Some(PromptBreakdown {
                input: 25665,
                cache_read: 43392,
                cache_write: 0
            })
        );
    }

    #[test]
    fn grok_available_command_records_report_bounded_tool_names() {
        let mut snapshot = Snapshot::default();
        assert!(snapshot.observe(
            "grok",
            &json!({"type":"available_commands",
                "tools":["read_file","bash"],"commands":["private command body"]
            })
        ));
        assert_eq!(
            snapshot.tools,
            Some(vec!["bash".into(), "read_file".into()])
        );
        assert!(
            !serde_json::to_string(&snapshot)
                .unwrap()
                .contains("private")
        );
        let many: Vec<_> = (0..ITEMS + 1).map(|n| format!("tool-{n}")).collect();
        snapshot.observe("grok", &json!({"type":"available_commands","tools":many}));
        assert_eq!(snapshot.tools.as_ref().unwrap().len(), ITEMS);
        assert!(snapshot.inventory_partial);
        snapshot.observe(
            "grok",
            &json!({"type":"tool_result",
                "content":{"type":"available_commands","tools":["fake"]}
            }),
        );
        assert_eq!(snapshot.tools.as_ref().unwrap().len(), ITEMS);
    }

    #[test]
    fn complete_record_parser_captures_metadata_without_timeline_noise() {
        let mut parser = crate::transcript::Parser::new("claude");
        let record = b"{\"type\":\"system\",\"subtype\":\"init\",\"tools\":[\"Read\"],\"mcp_servers\":[{\"name\":\"godot-mcp\",\"status\":\"connected\"}]}\n";
        assert!(parser.push_events(&record[..20]).is_empty());
        assert!(parser.take_inspection().is_none());
        assert!(parser.push_events(&record[20..]).is_empty());
        let snapshot = parser.take_inspection().unwrap();
        assert_eq!(snapshot.tools, Some(vec!["Read".into()]));
        assert_eq!(snapshot.mcp_servers[0].name, "godot-mcp");
        assert!(
            parser.take_inspection().is_none(),
            "unchanged polls do no disk work"
        );
    }

    #[test]
    fn codex_latest_context_is_not_cumulative_usage() {
        let mut s = Snapshot::default();
        s.observe(
            "codex",
            &json!({"type":"turn.completed","usage":{"input_tokens":100000}}),
        );
        assert_eq!(s.context_used, None);
        s.observe(
            "codex",
            &json!({"type":"tokenstat.context","contextUsed":2100,"contextWindow":1000000}),
        );
        assert_eq!(s.context_used, Some(2100));
        assert_eq!(s.context_window, Some(1000000));
    }

    #[test]
    fn agy_init_tools_and_step_usage_populate_inspection() {
        let mut parser = crate::transcript::Parser::new("agy");
        let stream = [
            json!({"event":"init","conversation_id":"root-conv","init":{"model":"gemini-4-hydrogen-low","tools":["run_command","read_file"]}}).to_string(),
            json!({"event":"step_update","step_update":{"conversation_id":"root-conv","step_index":1,"state":"DONE","step_type":"agent_response","usage":{"input_tokens":2341,"output_tokens":50,"thinking_tokens":20,"cache_read_tokens":9016,"total_tokens":2391}}}).to_string(),
            json!({"event":"step_update","step_update":{"conversation_id":"child-conv","step_index":1,"state":"DONE","step_type":"agent_response","usage":{"input_tokens":500,"output_tokens":10,"cache_read_tokens":0}}}).to_string(),
            json!({"event":"result","result":{"conversation_id":"root-conv","status":"SUCCESS","usage":{"input_tokens":99999,"output_tokens":500,"cache_read_tokens":99999}}}).to_string(),
        ]
        .join("\n")
            + "\n";
        parser.push_events(stream.as_bytes());
        let snapshot = parser.take_inspection().unwrap();
        assert_eq!(snapshot.model.as_deref(), Some("gemini-4-hydrogen-low"));
        assert_eq!(
            snapshot.tools,
            Some(vec!["read_file".into(), "run_command".into()])
        );
        assert_eq!(snapshot.context_used, Some(11_357));
        assert_eq!(snapshot.context_source.as_deref(), Some("lastInput"));
        assert_eq!(
            snapshot.context_breakdown,
            Some(PromptBreakdown {
                input: 2341,
                cache_read: 9016,
                cache_write: 0,
            })
        );
    }
}
