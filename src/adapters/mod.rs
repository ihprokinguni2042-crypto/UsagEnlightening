// SPDX-License-Identifier: GPL-3.0-only

//! Read-only adapters for supported harness formats.

mod aider;
mod claude;
mod codex;
mod gemini;
mod opencode;

pub use aider::Aider;
pub use claude::ClaudeCode;
pub use codex::Codex;
pub use gemini::GeminiCli;
pub use opencode::OpenCode;

use std::env;
use std::fs::{self, File, OpenOptions};
use std::io::{self, BufRead, BufReader, Read};
use std::os::unix::fs::OpenOptionsExt;
use std::path::{Path, PathBuf};

use chrono::{DateTime, Utc};
use serde_json::Value;

use crate::{ActivityCounts, HarnessAdapter, Observation, Source};

const MAX_LOG_BYTES: u64 = 128 * 1024 * 1024;
const MAX_LINE_BYTES: u64 = 4 * 1024 * 1024;
const MAX_FILES: usize = 15_000;

struct Locations {
    codex: PathBuf,
    claude: PathBuf,
    gemini: PathBuf,
    opencode: PathBuf,
    aider: Option<PathBuf>,
}

impl Locations {
    fn under(home: &Path) -> Self {
        Self {
            codex: home.join(".codex"),
            claude: home.join(".claude"),
            gemini: home.join(".gemini"),
            opencode: home.join(".local/share/opencode"),
            aider: Some(home.join("aider-usage.jsonl")),
        }
    }
}

/// Discover narrowly scoped files. A synthetic or explicitly selected home can
/// be supplied through USAGENLIGHTENING_HOME to isolate the sources.
pub fn discover() -> Vec<Source<'static>> {
    if env::var_os("USAGENLIGHTENING_DISABLE_DISCOVERY").is_some() {
        return Vec::new();
    }
    if let Some(home) = configured_path("USAGENLIGHTENING_HOME") {
        return discover_in(&home);
    }

    let mut locations = Locations::under(&configured_path("HOME").unwrap_or_default());
    locations.codex = configured_path("CODEX_HOME").unwrap_or(locations.codex);
    locations.claude = configured_path("CLAUDE_CONFIG_DIR").unwrap_or(locations.claude);
    locations.gemini = configured_path("GEMINI_CLI_HOME")
        .map(|home| home.join(".gemini"))
        .unwrap_or(locations.gemini);
    locations.opencode = configured_path("XDG_DATA_HOME")
        .map(|root| root.join("opencode"))
        .unwrap_or(locations.opencode);
    locations.aider = configured_path("USAGENLIGHTENING_AIDER_USAGE");
    collect_locations(&locations)
}

/// Discover harness files within the given home-shaped directory.
pub fn discover_in(home: &Path) -> Vec<Source<'static>> {
    collect_locations(&Locations::under(home))
}

fn configured_path(variable: &str) -> Option<PathBuf> {
    env::var_os(variable)
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
}

fn collect_locations(locations: &Locations) -> Vec<Source<'static>> {
    let mut sources = Vec::new();
    for directory in ["sessions", "archived_sessions"] {
        add_tree(
            &mut sources,
            &Codex,
            &locations.codex.join(directory),
            4,
            |path| has_name(path, "rollout-", &["jsonl"]),
        );
    }
    add_tree(
        &mut sources,
        &ClaudeCode,
        &locations.claude.join("projects"),
        5,
        |path| extension(path) == Some("jsonl"),
    );
    add_tree(
        &mut sources,
        &GeminiCli,
        &locations.gemini.join("tmp"),
        6,
        |path| {
            (has_name(path, "session-", &["json", "jsonl"])
                || has_name(path, "agent-", &["json", "jsonl"]))
                && path
                    .ancestors()
                    .skip(1)
                    .any(|parent| parent.file_name().is_some_and(|name| name == "chats"))
        },
    );

    let database = locations.opencode.join("opencode.db");
    if regular_path(&database) {
        sources.push(Source {
            adapter: &OpenCode,
            path: database,
        });
    }
    let legacy_storage = locations.opencode.join("storage");
    if directory_path(&legacy_storage) && sources.len() < MAX_FILES {
        sources.push(Source {
            adapter: &OpenCode,
            path: legacy_storage,
        });
    }
    if let Some(path) = locations.aider.as_ref().filter(|path| regular_path(path)) {
        sources.push(Source {
            adapter: &Aider,
            path: path.clone(),
        });
    }
    sources
}

fn add_tree(
    sources: &mut Vec<Source<'static>>,
    adapter: &'static dyn HarnessAdapter,
    root: &Path,
    depth: usize,
    includes: impl Fn(&Path) -> bool,
) {
    let remaining = MAX_FILES.saturating_sub(sources.len());
    sources.extend(
        walk(root, depth, remaining, includes)
            .into_iter()
            .map(|path| Source { adapter, path }),
    );
}

fn walk(
    root: &Path,
    depth: usize,
    max_files: usize,
    includes: impl Fn(&Path) -> bool,
) -> Vec<PathBuf> {
    let mut files = Vec::new();
    if !directory_path(root) {
        return files;
    }

    let mut pending = vec![(root.to_path_buf(), depth)];
    let mut visited = 0;
    while let Some((directory, depth)) = pending.pop() {
        let Ok(entries) = fs::read_dir(directory) else {
            continue;
        };
        for entry in entries.flatten() {
            if files.len() >= max_files || visited >= MAX_FILES * 4 {
                return files;
            }
            visited += 1;
            let Ok(kind) = entry.file_type() else {
                continue;
            };
            let path = entry.path();
            if kind.is_dir() && depth > 0 {
                pending.push((path, depth - 1));
            } else if kind.is_file() && includes(&path) {
                files.push(path);
            }
        }
    }
    files.sort_unstable();
    files
}

fn directory_path(path: &Path) -> bool {
    fs::symlink_metadata(path).is_ok_and(|details| details.is_dir())
}

fn regular_path(path: &Path) -> bool {
    fs::symlink_metadata(path).is_ok_and(|details| details.is_file())
}

fn extension(path: &Path) -> Option<&str> {
    path.extension().and_then(|value| value.to_str())
}

fn has_name(path: &Path, prefix: &str, suffixes: &[&str]) -> bool {
    path.file_name()
        .and_then(|name| name.to_str())
        .is_some_and(|name| name.starts_with(prefix))
        && extension(path).is_some_and(|suffix| suffixes.contains(&suffix))
}

fn log_reader(path: &Path) -> Option<io::Take<BufReader<File>>> {
    let file = OpenOptions::new()
        .read(true)
        .custom_flags(libc::O_NOFOLLOW | libc::O_NONBLOCK)
        .open(path)
        .ok()?;
    let details = file.metadata().ok()?;
    if !details.is_file() || details.len() > MAX_LOG_BYTES {
        return None;
    }
    Some(BufReader::new(file).take(details.len()))
}

fn json(path: &Path) -> Option<Value> {
    // A concurrent rewrite can leave an incomplete snapshot that a later refresh can read.
    serde_json::from_reader(log_reader(path)?).ok()
}

fn lines(path: &Path, mut emit: impl FnMut(Value)) -> io::Result<()> {
    let Some(mut reader) = log_reader(path) else {
        return Ok(());
    };
    let mut bytes = Vec::new();
    loop {
        bytes.clear();
        let length = (&mut reader)
            .take(MAX_LINE_BYTES + 1)
            .read_until(b'\n', &mut bytes)?;
        if length == 0 {
            break;
        }
        if length as u64 > MAX_LINE_BYTES {
            if !bytes.ends_with(b"\n") {
                reader.skip_until(b'\n')?;
            }
        } else if let Ok(value) = serde_json::from_slice(&bytes) {
            emit(value);
        }
    }
    Ok(())
}

fn text<'a>(record: &'a Value, field: &str) -> Option<&'a str> {
    record
        .get(field)?
        .as_str()
        .filter(|value| !value.is_empty())
}

fn count(record: &Value, field: &str) -> Option<u64> {
    record.get(field)?.as_u64()
}

fn timestamp(value: &str) -> Option<DateTime<Utc>> {
    DateTime::parse_from_rfc3339(value)
        .ok()
        .map(|stamp| stamp.to_utc())
}

fn model(record: &Value, field: &str) -> Option<String> {
    text(record, field)
        .filter(|name| crate::valid_model(name) && *name != "<synthetic>")
        .map(str::to_owned)
}

fn call(
    id: &str,
    at: DateTime<Utc>,
    model: Option<String>,
    delegated: Option<bool>,
) -> Observation {
    Observation {
        id: format!("call:{id}"),
        at,
        model,
        tokens: None,
        activity: ActivityCounts {
            tools: Some(1),
            subagents: delegated.map(u64::from),
        },
    }
}
