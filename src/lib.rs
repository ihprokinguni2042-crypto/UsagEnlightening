// SPDX-License-Identifier: GPL-3.0-only

//! Normalize recorded local harness metrics and query usage offline.

pub mod adapters;
mod sqlite;

use std::collections::BTreeMap;
use std::fmt::Write as _;
use std::path::{Path, PathBuf};
use std::str::FromStr;

use anyhow::{Result, bail};
use chrono::{DateTime, Datelike, Utc};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

const MAX_COUNT: u64 = 1_000_000_000_000;
const MAX_OBSERVATIONS: usize = 200_000;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct TokenCounts {
    pub input: Option<u64>,
    pub output: Option<u64>,
    pub cached: Option<u64>,
    pub reasoning: Option<u64>,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct ActivityCounts {
    pub tools: Option<u64>,
    pub subagents: Option<u64>,
}

#[derive(Clone, Debug)]
pub struct Observation {
    /// Stable identifier for a single accounting unit in this adapter's namespace.
    /// Repeated readings of that unit may fill in missing fields or increase counts.
    /// The store persists a digest of the identifier.
    pub id: String,
    pub at: DateTime<Utc>,
    pub model: Option<String>,
    pub tokens: Option<TokenCounts>,
    pub activity: ActivityCounts,
}

/// Implementations should read local, explicitly selected inputs and emit only
/// usage metadata. The store handles normalizing, deduplicating and reporting.
pub trait HarnessAdapter {
    fn harness(&self) -> &'static str;

    fn read(&self, path: &Path, emit: &mut dyn FnMut(Observation)) -> Result<()>;
}

pub struct Source<'a> {
    pub adapter: &'a dyn HarnessAdapter,
    pub path: PathBuf,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Period {
    #[default]
    Day,
    Week,
    Month,
}

impl FromStr for Period {
    type Err = anyhow::Error;

    fn from_str(value: &str) -> Result<Self> {
        match value {
            "day" => Ok(Self::Day),
            "week" => Ok(Self::Week),
            "month" => Ok(Self::Month),
            _ => bail!("period must be day, week, or month"),
        }
    }
}

impl Period {
    fn date_expression(self) -> &'static str {
        match self {
            Self::Day => "day",
            Self::Week => "date(day, 'weekday 0', '-6 days')",
            Self::Month => "date(day, 'start of month')",
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct ReportRow {
    pub period: String,
    pub harness: String,
    pub model: Option<String>,
    pub input: Option<u64>,
    pub output: Option<u64>,
    pub cached: Option<u64>,
    pub reasoning: Option<u64>,
    pub tools: Option<u64>,
    pub subagents: Option<u64>,
}

#[derive(Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Report {
    pub rows: Vec<ReportRow>,
}

pub struct Store {
    path: PathBuf,
}

impl Store {
    pub fn open(path: impl Into<PathBuf>) -> Result<Self> {
        let path = path.into();
        sqlite::prepare_path(&path)?;
        Ok(Self { path })
    }

    pub fn report(&self, period: Period) -> Result<Report> {
        self.write_report(BTreeMap::new(), period)
    }

    pub fn refresh(&self, sources: &[Source<'_>], period: Period) -> Result<Report> {
        let mut observations = BTreeMap::<String, Entry>::new();
        let mut over_limit = false;
        for source in sources {
            let harness = source.adapter.harness();
            if !valid_harness(harness) {
                bail!("adapter returned an invalid harness name");
            }
            source.adapter.read(&source.path, &mut |observation| {
                if over_limit {
                    return;
                }
                if let Some((key, entry)) = Entry::new(harness, observation) {
                    observations
                        .entry(key)
                        .and_modify(|current| current.merge(&entry))
                        .or_insert(entry);
                    over_limit = observations.len() > MAX_OBSERVATIONS;
                }
            })?;
            if over_limit {
                bail!("refresh exceeds the supported observation limit");
            }
        }
        self.write_report(observations, period)
    }

    fn write_report(
        &self,
        observations: BTreeMap<String, Entry>,
        period: Period,
    ) -> Result<Report> {
        let mut sql = String::from(SCHEMA);
        let mut entries = observations.into_iter().peekable();
        while entries.peek().is_some() {
            sql.push_str("INSERT INTO observations VALUES\n");
            for (index, (id, entry)) in entries.by_ref().take(256).enumerate() {
                if index != 0 {
                    sql.push_str(",\n");
                }
                entry.write_values(&mut sql, &id)?;
            }
            sql.push_str(MERGE);
        }
        sql.push_str("COMMIT;\n");
        write!(
            sql,
            "SELECT {} AS period, harness, model,
                CASE WHEN count(input) = sum(has_tokens) THEN sum(input) END AS input,
                CASE WHEN count(output) = sum(has_tokens) THEN sum(output) END AS output,
                CASE WHEN count(cached) = sum(has_tokens) THEN sum(cached) END AS cached,
                CASE WHEN count(reasoning) = sum(has_tokens) THEN sum(reasoning) END AS reasoning,
                sum(tools) AS tools,
                sum(subagents) AS subagents
             FROM observations
             GROUP BY period, harness, model
             ORDER BY period DESC, harness, model;",
            period.date_expression()
        )?;
        Ok(Report {
            rows: sqlite::query(&self.path, &sql, false)?,
        })
    }
}

const SCHEMA: &str = "BEGIN IMMEDIATE;
CREATE TEMP TABLE application_check (id INTEGER CHECK (id = 0x55534147));
INSERT INTO application_check
    SELECT CASE
        WHEN application_id <> 0 THEN application_id
        WHEN NOT EXISTS (SELECT 1 FROM sqlite_schema) THEN 0x55534147
        ELSE -1
    END
    FROM pragma_application_id;
PRAGMA application_id = 0x55534147;
CREATE TABLE IF NOT EXISTS observations (
    id TEXT PRIMARY KEY,
    day TEXT NOT NULL,
    harness TEXT NOT NULL,
    model TEXT,
    has_tokens INTEGER NOT NULL CHECK (has_tokens IN (0, 1)),
    input INTEGER,
    output INTEGER,
    cached INTEGER,
    reasoning INTEGER,
    tools INTEGER,
    subagents INTEGER
) STRICT, WITHOUT ROWID;
";

const MERGE: &str = "
ON CONFLICT(id) DO UPDATE SET day = min(day, excluded.day),
    model = coalesce(model, excluded.model),
    has_tokens = max(has_tokens, excluded.has_tokens),
    input = coalesce(max(input, excluded.input), input, excluded.input),
    output = coalesce(max(output, excluded.output), output, excluded.output),
    cached = coalesce(max(cached, excluded.cached), cached, excluded.cached),
    reasoning = coalesce(max(reasoning, excluded.reasoning), reasoning, excluded.reasoning),
    tools = coalesce(max(tools, excluded.tools), tools, excluded.tools),
    subagents = coalesce(max(subagents, excluded.subagents), subagents, excluded.subagents)
WHERE excluded.day < day OR (model IS NULL AND excluded.model IS NOT NULL)
   OR excluded.has_tokens > has_tokens
   OR coalesce(excluded.input, -1) > coalesce(input, -1)
   OR coalesce(excluded.output, -1) > coalesce(output, -1)
   OR coalesce(excluded.cached, -1) > coalesce(cached, -1)
   OR coalesce(excluded.reasoning, -1) > coalesce(reasoning, -1)
   OR coalesce(excluded.tools, -1) > coalesce(tools, -1)
   OR coalesce(excluded.subagents, -1) > coalesce(subagents, -1);
";

struct Entry {
    harness: &'static str,
    at: DateTime<Utc>,
    model: Option<String>,
    tokens: Option<TokenCounts>,
    activity: ActivityCounts,
}

impl Entry {
    fn new(harness: &'static str, mut observation: Observation) -> Option<(String, Self)> {
        if observation.id.is_empty()
            || observation.id.len() > 1024
            || !(1..=9999).contains(&observation.at.year())
        {
            return None;
        }
        observation.activity = ActivityCounts {
            tools: checked_count(observation.activity.tools),
            subagents: checked_count(observation.activity.subagents),
        };
        if observation.tokens.is_none() && observation.activity == ActivityCounts::default() {
            return None;
        }

        let mut digest = Sha256::new();
        digest.update(harness.as_bytes());
        digest.update([0]);
        digest.update(observation.id.as_bytes());
        let key = format!("{:x}", digest.finalize());
        let entry = Self {
            harness,
            at: observation.at,
            model: observation.model.filter(|name| valid_model(name)),
            tokens: observation.tokens.map(|tokens| TokenCounts {
                input: checked_count(tokens.input),
                output: checked_count(tokens.output),
                cached: checked_count(tokens.cached),
                reasoning: checked_count(tokens.reasoning),
            }),
            activity: observation.activity,
        };
        Some((key, entry))
    }

    fn merge(&mut self, other: &Self) {
        self.at = self.at.min(other.at);
        if self.model.is_none() {
            self.model.clone_from(&other.model);
        }
        let previous = self.tokens.unwrap_or_default();
        if let Some(next) = other.tokens {
            self.tokens = Some(TokenCounts {
                input: previous.input.max(next.input),
                output: previous.output.max(next.output),
                cached: previous.cached.max(next.cached),
                reasoning: previous.reasoning.max(next.reasoning),
            });
        }
        self.activity.tools = self.activity.tools.max(other.activity.tools);
        self.activity.subagents = self.activity.subagents.max(other.activity.subagents);
    }

    fn write_values(&self, sql: &mut String, id: &str) -> Result<()> {
        let tokens = self.tokens.unwrap_or_default();
        let model = self
            .model
            .as_deref()
            .map_or_else(|| "NULL".to_owned(), |model| format!("'{model}'"));
        write!(
            sql,
            "('{id}', '{}', '{}', {model}, {}, {}, {}, {}, {}, {}, {})",
            self.at.date_naive(),
            self.harness,
            u8::from(self.tokens.is_some()),
            sql_value(tokens.input),
            sql_value(tokens.output),
            sql_value(tokens.cached),
            sql_value(tokens.reasoning),
            sql_value(self.activity.tools),
            sql_value(self.activity.subagents)
        )?;
        Ok(())
    }
}

fn sql_value(value: Option<u64>) -> String {
    value.map_or_else(|| "NULL".to_owned(), |number| number.to_string())
}

fn checked_count(value: Option<u64>) -> Option<u64> {
    value.filter(|&number| number <= MAX_COUNT)
}

fn valid_harness(value: &str) -> bool {
    !value.is_empty()
        && value.len() <= 32
        && value
            .bytes()
            .all(|byte| byte.is_ascii_lowercase() || byte.is_ascii_digit() || byte == b'-')
}

fn valid_model(value: &str) -> bool {
    !value.is_empty()
        && value.len() <= 100
        && !value.contains("://")
        && value
            .bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || b"-_./:@+".contains(&byte))
        && !value.split('/').any(|part| {
            let part = part.to_ascii_lowercase();
            part.starts_with("sk-")
                || part.starts_with("ghp_")
                || part.starts_with("github_pat_")
                || part.starts_with("xox")
                || part.starts_with("aiza")
                || part.starts_with("akia")
        })
}
