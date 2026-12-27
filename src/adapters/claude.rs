// SPDX-License-Identifier: GPL-3.0-only

use std::path::Path;

use anyhow::Result;
use serde_json::Value;

use crate::{ActivityCounts, HarnessAdapter, Observation, TokenCounts};

use super::{call, count, lines, model, text, timestamp};

pub struct ClaudeCode;

impl HarnessAdapter for ClaudeCode {
    fn harness(&self) -> &'static str {
        "claude-code"
    }

    fn read(&self, path: &Path, emit: &mut dyn FnMut(Observation)) -> Result<()> {
        lines(path, |record| assistant(&record, emit))?;
        Ok(())
    }
}

fn assistant(record: &Value, emit: &mut dyn FnMut(Observation)) {
    if text(record, "type") != Some("assistant") {
        return;
    }
    let message = &record["message"];
    let (Some(id), Some(at)) = (
        text(message, "id"),
        text(record, "timestamp").and_then(timestamp),
    ) else {
        return;
    };
    if text(message, "model") == Some("<synthetic>") {
        return;
    }
    let model = model(message, "model");
    let usage = &message["usage"];
    let content = message["content"].as_array();
    emit(Observation {
        id: format!("message:{id}"),
        at,
        model: model.clone(),
        tokens: usage.is_object().then(|| TokenCounts {
            input: count(usage, "input_tokens"),
            output: count(usage, "output_tokens"),
            cached: count(usage, "cache_read_input_tokens"),
            reasoning: None,
        }),
        activity: ActivityCounts {
            tools: content.map(|_| 0),
            subagents: content.map(|_| 0),
        },
    });

    for item in content.into_iter().flatten() {
        if text(item, "type") != Some("tool_use") {
            continue;
        }
        let Some(call_id) = text(item, "id") else {
            continue;
        };
        let delegated = text(item, "name").map(|name| matches!(name, "Agent" | "Task"));
        emit(call(call_id, at, model.clone(), delegated));
    }
}
