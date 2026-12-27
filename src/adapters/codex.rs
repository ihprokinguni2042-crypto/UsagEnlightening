// SPDX-License-Identifier: GPL-3.0-only

use std::path::Path;

use anyhow::Result;
use chrono::{DateTime, Utc};
use serde_json::Value;

use crate::{ActivityCounts, HarnessAdapter, Observation, TokenCounts};

use super::{call, count, lines, model, text, timestamp};

pub struct Codex;

impl HarnessAdapter for Codex {
    fn harness(&self) -> &'static str {
        "codex"
    }

    fn read(&self, path: &Path, emit: &mut dyn FnMut(Observation)) -> Result<()> {
        let mut state = Rollout::default();
        lines(path, |record| state.record(&record, emit))?;
        Ok(())
    }
}

#[derive(Default)]
struct Rollout {
    session: Option<String>,
    model: Option<String>,
    fork_start: Option<DateTime<Utc>>,
    previous: Option<TokenCounts>,
}

impl Rollout {
    fn record(&mut self, record: &Value, emit: &mut dyn FnMut(Observation)) {
        let payload = &record["payload"];
        let at = text(record, "timestamp").and_then(timestamp);
        match text(record, "type") {
            Some("session_meta") => {
                self.session = text(payload, "id").map(str::to_owned);
                if text(payload, "forked_from_id").is_some() {
                    self.fork_start = text(payload, "timestamp").and_then(timestamp).or(at);
                }
            }
            Some("turn_context") => {
                self.model = model(payload, "model");
            }
            Some("event_msg") if text(payload, "type") == Some("token_count") => {
                if let Some(at) = at {
                    self.tokens(at, payload, emit);
                }
            }
            Some("response_item") => {
                if let Some(at) = at.filter(|at| self.is_local(at)) {
                    self.activity(at, payload, emit);
                }
            }
            _ => {}
        }
    }

    fn is_local(&self, at: &DateTime<Utc>) -> bool {
        self.fork_start.is_none_or(|fork| *at >= fork)
    }

    fn tokens(&mut self, at: DateTime<Utc>, payload: &Value, emit: &mut dyn FnMut(Observation)) {
        let info = &payload["info"];
        let Some(total) = snapshot(&info["total_token_usage"]) else {
            return;
        };
        let previous = self.previous.replace(total);
        if !self.is_local(&at) || previous == Some(total) {
            return;
        }
        let Some(session) = self.session.as_deref() else {
            return;
        };

        let last = snapshot(&info["last_token_usage"]);
        let usage = match previous {
            Some(baseline) if total_decreased(total, baseline) => return,
            Some(baseline) => difference(total, baseline),
            None => {
                // A new rollout starts with one recorded completion. If the first
                // snapshot is already cumulative, a matching last sample is needed.
                if last.is_some_and(|value| value != total) {
                    return;
                }
                total
            }
        };
        if !has_usage(usage) {
            return;
        }

        emit(Observation {
            id: format!("tokens:{session}:{}", at.to_rfc3339()),
            at,
            model: self.model.clone(),
            tokens: Some(usage),
            activity: ActivityCounts::default(),
        });
    }

    fn activity(&self, at: DateTime<Utc>, payload: &Value, emit: &mut dyn FnMut(Observation)) {
        if !matches!(
            text(payload, "type"),
            Some("function_call" | "custom_tool_call")
        ) {
            return;
        }
        let Some(id) = text(payload, "call_id") else {
            return;
        };
        let delegated = text(payload, "name").map(|name| {
            let name = name.rsplit(['.', '/']).next().unwrap_or_default();
            name == "spawn_agent"
        });
        emit(call(id, at, self.model.clone(), delegated));
    }
}

fn snapshot(usage: &Value) -> Option<TokenCounts> {
    let counters = TokenCounts {
        input: count(usage, "input_tokens"),
        output: count(usage, "output_tokens"),
        cached: count(usage, "cached_input_tokens"),
        reasoning: count(usage, "reasoning_output_tokens"),
    };
    (counters != TokenCounts::default()).then_some(counters)
}

fn has_usage(counts: TokenCounts) -> bool {
    [counts.input, counts.output, counts.cached, counts.reasoning]
        .into_iter()
        .flatten()
        .any(|number| number > 0)
}

fn total_decreased(current: TokenCounts, previous: TokenCounts) -> bool {
    [
        (current.input, previous.input),
        (current.output, previous.output),
        (current.cached, previous.cached),
        (current.reasoning, previous.reasoning),
    ]
    .into_iter()
    .any(|(current, previous)| matches!((current, previous), (Some(a), Some(b)) if a < b))
}

fn difference(current: TokenCounts, previous: TokenCounts) -> TokenCounts {
    let delta = |current: Option<u64>, previous: Option<u64>| current?.checked_sub(previous?);
    TokenCounts {
        input: delta(current.input, previous.input),
        output: delta(current.output, previous.output),
        cached: delta(current.cached, previous.cached),
        reasoning: delta(current.reasoning, previous.reasoning),
    }
}
