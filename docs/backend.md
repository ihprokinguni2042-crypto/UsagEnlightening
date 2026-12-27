# Usage backend

UsagEnlightening collects local usage metadata. The Rust CLI and the desktop use the same SQLite database and report schema.

## Build and run

The backend targets Linux. It requires Rust 1.85 or later to build and the SQLite shell from SQLite 3.38 or later at runtime. Most distributions package the shell as `sqlite3`.

```sh
cargo build --locked
./target/debug/usagenlightening refresh
./target/debug/usagenlightening report week
./target/debug/usagenlightening report month
```

`refresh [day|week|month]` imports the discovered sources and returns a report. `report [day|week|month]` queries the app database. Both default to daily buckets. Each command writes one JSON object to stdout. Errors use stderr and a nonzero exit status.

```json
{"rows":[{"period":"2026-01-05","harness":"codex","model":"gpt-example","input":28,"output":4,"cached":null,"reasoning":null,"tools":1,"subagents":null}]}
```

`period` is a UTC calendar date. Weekly buckets start on Monday, and monthly buckets start on the first day of the month. Reports include all retained buckets in descending date order. A row is grouped by bucket, harness and model. Missing model IDs and counters are `null`. A token subtotal requires that field to be present for each token observation in its bucket. Activity totals count explicitly recorded calls and subagent starts.

Each adapter preserves the source's input and output definitions. Anthropic's `input_tokens`, for example, omits cache reads and cache creation. Codex and Gemini use their reported prompt token totals. The cached field reports reads where the source supplies them.

## Local sources

| Harness | Supported source | Accounting |
| --- | --- | --- |
| Codex | `~/.codex/sessions/` and `~/.codex/archived_sessions/` rollout JSONL | Cumulative token differences, model context, function and custom calls, and `spawn_agent` invocations. Copied fork history supplies a baseline. |
| Claude Code | `~/.claude/projects/` transcript and subagent JSONL | Assistant message IDs reconcile streaming samples. Tool-use IDs deduplicate calls. `Agent` and the earlier `Task` name identify subagent invocations. |
| Gemini CLI | `~/.gemini/tmp/<project>/chats/session-*.json{,l}` | Per-message counters, tool-call IDs and explicit subagent session metadata. JSON snapshots, append-only records and legacy checkpoints share message identity. |
| OpenCode | `~/.local/share/opencode/opencode.db` and legacy `storage/` trees | Assistant step-finish parts provide per-completion token counters. Tool parts use call IDs. The built-in `task` tool identifies subagent invocations. |
| Aider | Opt-in provider-usage JSONL from the bundled capture script | Provider response IDs deduplicate input, output and optional cache/reasoning counts. Tool and subagent counts are unavailable. |

Primary format and location references

- Codex rollout token state and replay behavior. [OpenAI Codex session source](https://github.com/openai/codex/blob/main/codex-rs/core/src/session/mod.rs) · [OpenAI Codex token-usage state](https://github.com/openai/codex/blob/main/codex-rs/core/src/state/session.rs)
- Claude Code local transcript location, subagent records and cache counters. [Claude Code session documentation](https://code.claude.com/docs/en/how-claude-code-works#work-with-sessions) · [Claude Code hooks reference](https://code.claude.com/docs/en/hooks) · [Anthropic prompt caching](https://platform.claude.com/docs/en/build-with-claude/prompt-caching)
- Gemini CLI session storage and record types. [Gemini CLI session management](https://geminicli.com/docs/cli/session-management/) · [Gemini CLI recording types](https://github.com/google-gemini/gemini-cli/blob/main/packages/core/src/services/chatRecordingTypes.ts)
- OpenCode data, database and per-step accounting. [OpenCode CLI documentation](https://opencode.ai/docs/cli/#db) · [OpenCode session processor](https://github.com/anomalyco/opencode/blob/dev/packages/opencode/src/session/processor.ts)
- Aider completion settings and LiteLLM's usage callback. [Aider options](https://aider.chat/docs/config/options.html) · [Aider completion adapter](https://github.com/Aider-AI/aider/blob/main/aider/sendchat.py) · [LiteLLM callbacks](https://docs.litellm.ai/docs/observability/custom_callback)

### Aider capture

Run the capture script with the Python environment containing Aider and LiteLLM. Use an absolute path in a directory you control. Pass your usual Aider arguments to the script. It selects Aider's non-streaming mode to capture complete responses.

```sh
USAGENLIGHTENING_AIDER_USAGE=/absolute/path/aider-usage.jsonl \
  python3 src/adapters/aider_capture.py --model your-model

USAGENLIGHTENING_AIDER_USAGE=/absolute/path/aider-usage.jsonl \
  ./target/debug/usagenlightening refresh
```

The desktop reads the same file when launched with the variable set. Aider's ordinary chat history and rounded terminal summaries lack the exact per-response fields consumed by this adapter.

### Paths and isolation

`USAGENLIGHTENING_DB` selects the app database. The default is `$XDG_STATE_HOME/usagenlightening/usage.sqlite3`, with `~/.local/state/usagenlightening/usage.sqlite3` as the fallback. New database files use mode `0600`.

`CODEX_HOME`, `CLAUDE_CONFIG_DIR`, `GEMINI_CLI_HOME` and `XDG_DATA_HOME` select harness roots. `USAGENLIGHTENING_AIDER_USAGE` selects the opt-in Aider file. For a home-shaped test tree, set `USAGENLIGHTENING_HOME` instead. Under that tree the Aider fixture is named `aider-usage.jsonl`. Set `USAGENLIGHTENING_DISABLE_DISCOVERY=1` to disable all harness reads.

```sh
USAGENLIGHTENING_DISABLE_DISCOVERY=1 USAGENLIGHTENING_DB=:memory: \
  ./target/debug/usagenlightening refresh
```

The database stores only normalized metadata, counters and digests of stable observation IDs. Conversation content, prompts, tool arguments, credentials and source paths are outside the persistence schema. Source logs are read-only inputs. OpenCode uses immutable reads for checkpointed files and SQLite's read-only WAL access when sidecars are already present. Active WAL reads use the shared-memory coordination file. A changing snapshot is deferred until the next refresh. [SQLite URI parameters](https://www.sqlite.org/uri.html) · [SQLite read-only WAL](https://www.sqlite.org/wal.html#read_only_databases)

### Supported boundaries

Imports depend on the fields present in the local records. Codex legacy snapshots use turn context for model attribution. A first cumulative snapshot whose last-response count conflicts with the total is treated as a baseline. OpenCode accounts from step-finish records. An incompatible table layout or a changing snapshot stays pending for another refresh. Aider capture applies to new non-streaming requests launched through the wrapper.

A refresh scans bounded harness directories and reads regular files. Individual text logs are limited to 128 MiB, and JSONL lines are limited to 4 MiB. Source discovery is bounded to 15,000 files and a refresh to 200,000 normalized observations. OpenCode database and WAL files have a 512 MiB limit each. A malformed, unavailable or oversized source can yield no new observations. Previously imported metrics remain available when logs rotate.

## Adapter SDK

Implement `HarnessAdapter::harness` with a stable lowercase ID and `HarnessAdapter::read` with a local path reader. Emit one `Observation` per accounting unit. Use the same observation ID for repeated readings, a `jiff::Timestamp` for the UTC instant, and optional fields for the recorded counters. Provide an explicitly selected path through `Source` and pass the sources to `Store::refresh`. The store merges repeated observations, writes metrics in a transaction and returns a typed `Report`.

## Verification

```sh
cargo fmt --check
cargo clippy --locked --all-targets -- -D warnings
cargo test --locked
cargo build --locked
python3 -B -m unittest discover -s tests -p 'test_*.py'
```

The tests build synthetic transcripts, SQLite records and callback metadata. The CLI smoke test uses an in-memory database with discovery disabled.
