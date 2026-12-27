// SPDX-License-Identifier: GPL-3.0-only

use std::collections::HashMap;
use std::fmt::Write as _;
use std::fs;
use std::io::ErrorKind;
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};

use anyhow::Result;
use chrono::DateTime;
use serde::Deserialize;
use serde_json::Value;

use crate::{ActivityCounts, HarnessAdapter, Observation, TokenCounts, sqlite};

use super::{
    MAX_FILES, call, count, directory_path, extension, json, model, regular_path, text, walk,
};

pub struct OpenCode;

impl HarnessAdapter for OpenCode {
    fn harness(&self) -> &'static str {
        "opencode"
    }

    fn read(&self, path: &Path, emit: &mut dyn FnMut(Observation)) -> Result<()> {
        if directory_path(path) {
            legacy(path, emit);
        } else {
            database(path, emit)?;
        }
        Ok(())
    }
}

#[derive(Deserialize)]
struct Part {
    id: String,
    kind: String,
    model: Option<String>,
    at: i64,
    tool: Option<String>,
    call_id: Option<String>,
    input: Option<u64>,
    output: Option<u64>,
    cached: Option<u64>,
    reasoning: Option<u64>,
}

impl Part {
    fn observation(self) -> Option<Observation> {
        let at = DateTime::from_timestamp_millis(self.at)?;
        match self.kind.as_str() {
            "step-finish" => Some(Observation {
                id: format!("step:{}", self.id),
                at,
                model: self.model,
                tokens: Some(TokenCounts {
                    input: self.input,
                    output: self.output,
                    cached: self.cached,
                    reasoning: self.reasoning,
                }),
                activity: ActivityCounts::default(),
            }),
            "tool" => {
                let delegated = self.tool.as_deref().map(|name| name == "task");
                Some(call(
                    self.call_id.as_deref().unwrap_or(&self.id),
                    at,
                    self.model,
                    delegated,
                ))
            }
            _ => None,
        }
    }
}

fn legacy(root: &Path, emit: &mut dyn FnMut(Observation)) {
    let mut messages = HashMap::new();
    for path in walk(&root.join("message"), 2, MAX_FILES, json_file) {
        let Some(message) = json(&path) else {
            continue;
        };
        if text(&message, "role") != Some("assistant") {
            continue;
        }
        if let Some(id) = text(&message, "id") {
            messages.insert(
                id.to_owned(),
                (
                    message["time"]["created"].as_i64(),
                    model(&message, "modelID"),
                ),
            );
        }
    }

    for path in walk(&root.join("part"), 2, MAX_FILES, json_file) {
        let Some(part) = json(&path) else {
            continue;
        };
        let Some((at, model)) = text(&part, "messageID").and_then(|id| messages.get(id)) else {
            continue;
        };
        let Some(at) = part["state"]["time"]["start"].as_i64().or(*at) else {
            continue;
        };
        if let Some(observation) = legacy_part(&part, at, model.clone()).and_then(Part::observation)
        {
            emit(observation);
        }
    }
}

fn json_file(path: &Path) -> bool {
    extension(path) == Some("json")
}

fn legacy_part(part: &Value, at: i64, model: Option<String>) -> Option<Part> {
    let tokens = &part["tokens"];
    Some(Part {
        id: text(part, "id")?.to_owned(),
        kind: text(part, "type")?.to_owned(),
        model,
        at,
        tool: text(part, "tool").map(str::to_owned),
        call_id: text(part, "callID").map(str::to_owned),
        input: count(tokens, "input"),
        output: count(tokens, "output"),
        cached: count(&tokens["cache"], "read"),
        reasoning: count(tokens, "reasoning"),
    })
}

const MAX_DB_BYTES: u64 = 512 * 1024 * 1024;
const MAX_PARTS: usize = 200_000;

fn database(path: &Path, emit: &mut dyn FnMut(Observation)) -> Result<()> {
    let Some(before) = fingerprint(path) else {
        return Ok(());
    };
    let current_wal = before.1.as_ref().is_some_and(|wal| wal.length > 0);
    if current_wal && !regular_path(&sidecar(path, "-shm")) {
        return Ok(());
    }
    let uri = readonly_uri(path, !current_wal)?;
    let Ok(records) = sqlite::query::<Value>(&uri, PARTS_QUERY, true) else {
        // Missing or incompatible schema, incomplete write, or corrupt source.
        return Ok(());
    };
    if records.len() > MAX_PARTS || fingerprint(path).as_ref() != Some(&before) {
        return Ok(());
    }
    for record in records
        .into_iter()
        .filter_map(|record| serde_json::from_value::<Part>(record).ok())
        .filter_map(Part::observation)
    {
        emit(record);
    }
    Ok(())
}

fn readonly_uri(path: &Path, immutable: bool) -> Result<PathBuf> {
    let path = std::path::absolute(path)?;
    let mut uri = String::from("file:");
    for &byte in path.as_os_str().as_encoded_bytes() {
        if byte.is_ascii_alphanumeric() || b"/.-_~".contains(&byte) {
            uri.push(char::from(byte));
        } else {
            write!(&mut uri, "%{byte:02X}")?;
        }
    }
    uri.push_str("?mode=ro");
    if immutable {
        uri.push_str("&immutable=1");
    }
    Ok(PathBuf::from(uri))
}

#[derive(PartialEq, Eq)]
struct FileMark {
    device: u64,
    inode: u64,
    length: u64,
    modified: (i64, i64),
    changed: (i64, i64),
}

impl FileMark {
    fn from_metadata(meta: fs::Metadata) -> Option<Self> {
        (meta.is_file() && meta.len() <= MAX_DB_BYTES).then(|| Self {
            device: meta.dev(),
            inode: meta.ino(),
            length: meta.len(),
            modified: (meta.mtime(), meta.mtime_nsec()),
            changed: (meta.ctime(), meta.ctime_nsec()),
        })
    }
}

fn fingerprint(path: &Path) -> Option<(FileMark, Option<FileMark>)> {
    // Defer rollback-journal recovery to OpenCode and discard a source that
    // changes while its usage snapshot is being captured.
    if !matches!(
        fs::symlink_metadata(sidecar(path, "-journal")),
        Err(error) if error.kind() == ErrorKind::NotFound
    ) {
        return None;
    }
    let database = FileMark::from_metadata(fs::symlink_metadata(path).ok()?)?;
    let wal = match fs::symlink_metadata(sidecar(path, "-wal")) {
        Ok(meta) => Some(FileMark::from_metadata(meta)?),
        Err(error) if error.kind() == ErrorKind::NotFound => None,
        Err(_) => return None,
    };
    Some((database, wal))
}

fn sidecar(path: &Path, suffix: &str) -> PathBuf {
    let mut name = path.as_os_str().to_owned();
    name.push(suffix);
    PathBuf::from(name)
}

// Only named metadata is selected. Conversation bodies and tool payloads stay
// in the source. Full per-message totals are not added to per-step counters.
const PARTS_QUERY: &str = "
WITH source_parts AS MATERIALIZED (
    SELECT part.id, part.time_created, part.data, message.data AS parent
    FROM part JOIN message ON message.id = part.message_id
    WHERE json_valid(part.data) AND json_valid(message.data)
)
SELECT id, time_created AS at, json_extract(data, '$.type') AS kind,
    json_extract(parent, '$.modelID') AS model,
    json_extract(data, '$.tool') AS tool, json_extract(data, '$.callID') AS call_id,
    json_extract(data, '$.tokens.input') AS input,
    json_extract(data, '$.tokens.output') AS output,
    json_extract(data, '$.tokens.cache.read') AS cached,
    json_extract(data, '$.tokens.reasoning') AS reasoning
FROM source_parts
WHERE json_extract(data, '$.type') IN ('step-finish', 'tool')
  AND json_extract(parent, '$.role') = 'assistant'
LIMIT 200001;";
