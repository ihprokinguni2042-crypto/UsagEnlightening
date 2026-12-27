// SPDX-License-Identifier: GPL-3.0-only

use std::path::Path;

use anyhow::Result;

use crate::{ActivityCounts, HarnessAdapter, Observation, TokenCounts};

use super::{count, lines, model, text, timestamp};

pub struct Aider;

impl HarnessAdapter for Aider {
    fn harness(&self) -> &'static str {
        "aider"
    }

    fn read(&self, path: &Path, emit: &mut dyn FnMut(Observation)) -> Result<()> {
        lines(path, |record| {
            if text(&record, "schema") != Some("usagenlightening.aider.v1") {
                return;
            }
            let (Some(id), Some(at)) = (
                text(&record, "response_id"),
                text(&record, "timestamp").and_then(timestamp),
            ) else {
                return;
            };
            let usage = &record["usage"];
            let tokens = TokenCounts {
                input: count(usage, "prompt_tokens"),
                output: count(usage, "completion_tokens"),
                cached: count(&usage["prompt_tokens_details"], "cached_tokens"),
                reasoning: count(&usage["completion_tokens_details"], "reasoning_tokens"),
            };
            if tokens != TokenCounts::default() {
                emit(Observation {
                    id: format!("response:{id}"),
                    at,
                    model: model(&record, "model"),
                    tokens: Some(tokens),
                    activity: ActivityCounts::default(),
                });
            }
        })?;
        Ok(())
    }
}
