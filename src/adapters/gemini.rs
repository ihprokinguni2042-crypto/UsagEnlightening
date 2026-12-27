// SPDX-License-Identifier: GPL-3.0-only

use std::path::Path;

use anyhow::Result;
use chrono::{DateTime, Utc};
use serde_json::Value;

use crate::{ActivityCounts, HarnessAdapter, Observation, TokenCounts};

use super::{call, count, extension, json, lines, model, text, timestamp};

pub struct GeminiCli;

impl HarnessAdapter for GeminiCli {
    fn harness(&self) -> &'static str {
        "gemini-cli"
    }

    fn read(&self, path: &Path, emit: &mut dyn FnMut(Observation)) -> Result<()> {
        let mut session = Session::default();
        if extension(path) == Some("jsonl") {
            lines(path, |record| session.record(&record, emit))?;
        } else if let Some(record) = json(path) {
            session.record(&record, emit);
        }
        session.emit_agent(emit);
        Ok(())
    }
}

#[derive(Default)]
struct Session {
    id: Option<String>,
    start: Option<DateTime<Utc>>,
    subagent: bool,
    parent_call: Option<String>,
    model: Option<String>,
}

impl Session {
    fn record(&mut self, record: &Value, emit: &mut dyn FnMut(Observation)) {
        if text(record, "type") == Some("gemini") {
            message(record, emit);
        }

        // Checkpoints can carry prior messages. Dedupe by stable message and
        // call IDs. Content-only patches and rewinds do not reverse usage.
        for metadata in [record, &record["$set"]] {
            if let Some(messages) = metadata["messages"].as_array() {
                for item in messages {
                    message(item, emit);
                }
            }
            if let Some(id) = text(metadata, "sessionId") {
                self.id = Some(id.to_owned());
            }
            if let Some(start) = text(metadata, "startTime").and_then(timestamp) {
                self.start = Some(start);
            }
            self.subagent |= text(metadata, "kind") == Some("subagent");
            let agent = &metadata["subagentMetadata"];
            if let Some(id) = text(agent, "parentCallId") {
                self.parent_call = Some(id.to_owned());
            }
            if let Some(name) = model(agent, "model") {
                self.model = Some(name);
            }
        }
    }

    fn emit_agent(self, emit: &mut dyn FnMut(Observation)) {
        if !self.subagent {
            return;
        }
        if let (Some(id), Some(at)) = (self.parent_call.or(self.id), self.start) {
            emit(Observation {
                id: format!("subagent:{id}"),
                at,
                model: self.model,
                tokens: None,
                activity: ActivityCounts {
                    tools: None,
                    subagents: Some(1),
                },
            });
        }
    }
}

fn message(record: &Value, emit: &mut dyn FnMut(Observation)) {
    if text(record, "type") != Some("gemini") {
        return;
    }
    let (Some(id), Some(at)) = (
        text(record, "id"),
        text(record, "timestamp").and_then(timestamp),
    ) else {
        return;
    };
    let name = model(record, "model");
    let usage = &record["tokens"];
    let tools = record["toolCalls"].as_array();
    emit(Observation {
        id: format!("message:{id}"),
        at,
        model: name.clone(),
        tokens: usage.is_object().then(|| TokenCounts {
            input: count(usage, "input"),
            output: count(usage, "output"),
            cached: count(usage, "cached"),
            reasoning: count(usage, "thoughts"),
        }),
        activity: ActivityCounts {
            tools: tools.map(|_| 0),
            subagents: None,
        },
    });

    for item in tools.into_iter().flatten() {
        if let Some(id) = text(item, "id") {
            let at = text(item, "timestamp").and_then(timestamp).unwrap_or(at);
            emit(call(id, at, name.clone(), None));
        }
    }
}
