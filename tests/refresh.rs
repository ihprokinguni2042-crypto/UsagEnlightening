// SPDX-License-Identifier: GPL-3.0-only

use std::fs;
use std::io::Write;
use std::os::unix::fs::{PermissionsExt, symlink};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

use serde_json::{Value, json};
use tempfile::tempdir;
use usagenlightening::{Period, Report, Store, adapters};

fn file(root: &Path, relative: &str, content: impl AsRef<[u8]>) -> PathBuf {
    let path = root.join(relative);
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(&path, content).unwrap();
    path
}

fn json_lines(root: &Path, relative: &str, records: &[Value]) -> PathBuf {
    let mut log = records
        .iter()
        .map(Value::to_string)
        .collect::<Vec<_>>()
        .join("\n");
    log.push_str("\n{incomplete");
    file(root, relative, log)
}

fn row(report: &Report, harness: &str, model: &str) -> usagenlightening::ReportRow {
    report
        .rows
        .iter()
        .find(|row| row.harness == harness && row.model.as_deref() == Some(model))
        .unwrap_or_else(|| panic!("missing {harness}/{model} in {report:?}"))
        .clone()
}

fn token_state(input: u64, output: u64) -> Value {
    json!({
        "input_tokens": input, "output_tokens": output,
        "cached_input_tokens": 2, "reasoning_output_tokens": 1
    })
}

fn codex_record(at: &str, kind: &str, payload: Value) -> Value {
    json!({"timestamp": at, "type": kind, "payload": payload})
}

fn codex_usage(at: &str, input: u64, output: u64, last: Value) -> Value {
    codex_record(
        at,
        "event_msg",
        json!({"type":"token_count", "info": {
            "total_token_usage": token_state(input, output), "last_token_usage": last
        }}),
    )
}

#[test]
fn codex_deltas_deduplicate_snapshots_archives_and_forks_across_periods() {
    let root = tempdir().unwrap();
    let home = root.path();
    let sunday = "2026-01-04T23:59:30Z";
    let monday = "2026-01-05T00:00:30Z";
    let tool = codex_record(
        sunday,
        "response_item",
        json!({"type":"function_call", "call_id":"codex-call-1", "name":"spawn_agent",
            "arguments":"private fixture prompt"}),
    );
    let originals = [
        codex_record(sunday, "session_meta", json!({"id":"codex-session-1"})),
        codex_record(sunday, "turn_context", json!({"model":"gpt-synthetic-one"})),
        codex_usage(sunday, 12, 4, token_state(12, 4)),
        tool.clone(),
        tool,
        // Status refreshes can repeat the previous cumulative snapshot.
        codex_usage(monday, 12, 4, token_state(12, 4)),
        codex_record(monday, "turn_context", json!({"model":"gpt-synthetic-two"})),
        codex_usage(monday, 20, 7, token_state(8, 3)),
    ];
    let active = json_lines(
        home,
        ".codex/sessions/2026/01/04/rollout-parent.jsonl",
        &originals,
    );
    let archive = file(
        home,
        ".codex/archived_sessions/rollout-parent.jsonl",
        fs::read(&active).unwrap(),
    );
    let fork_at = "2026-01-05T00:01:00Z";
    let mut fork = originals.to_vec();
    fork[0] = codex_record(
        fork_at,
        "session_meta",
        json!({"id":"codex-session-2", "forked_from_id":"codex-session-1", "timestamp":fork_at}),
    );
    fork.push(codex_usage(fork_at, 24, 9, token_state(4, 2)));
    json_lines(home, ".codex/sessions/2026/01/05/rollout-fork.jsonl", &fork);

    let db = home.join("state/usage.db");
    let store = Store::open(&db).unwrap();
    let sources = adapters::discover_in(home);
    assert_eq!(sources.len(), 3);
    let daily = store.refresh(&sources, Period::Day).unwrap();
    assert_eq!(daily.rows.len(), 2);
    let first = row(&daily, "codex", "gpt-synthetic-one");
    assert_eq!(first.period, "2026-01-04");
    assert_eq!(first.input, Some(12));
    assert_eq!(first.cached, Some(2));
    assert_eq!(first.tools, Some(1));
    assert_eq!(first.subagents, Some(1));
    let second = row(&daily, "codex", "gpt-synthetic-two");
    assert_eq!(second.period, "2026-01-05");
    assert_eq!(second.input, Some(12));
    assert_eq!(second.output, Some(5));
    assert_eq!(second.tools, None);
    assert_eq!(store.refresh(&sources, Period::Day).unwrap(), daily);
    assert_eq!(
        row(
            &store.report(Period::Week).unwrap(),
            "codex",
            "gpt-synthetic-one"
        )
        .period,
        "2025-12-29"
    );
    assert_eq!(
        row(
            &store.report(Period::Month).unwrap(),
            "codex",
            "gpt-synthetic-two"
        )
        .period,
        "2026-01-01"
    );
    assert_eq!(
        fs::metadata(&db).unwrap().permissions().mode() & 0o777,
        0o600
    );

    let bytes = fs::read(db).unwrap();
    let printable = String::from_utf8_lossy(&bytes);
    assert!(!printable.contains("private fixture prompt"));
    assert!(!printable.contains("codex-session-1"));
    assert!(!printable.contains("codex-call-1"));
    assert_eq!(fs::read(archive).unwrap(), fs::read(active).unwrap());
}

#[test]
fn claude_streaming_partials_keep_one_message_and_one_call() {
    let root = tempdir().unwrap();
    let assistant = |output, content| {
        json!({
            "type":"assistant", "timestamp":"2026-01-06T01:00:00+02:00",
            "message":{"id":"msg-test", "model":"claude-example",
                "usage":{"input_tokens":17,"output_tokens":output,"cache_read_input_tokens":23},
                "content":content}
        })
    };
    let tool = json!({"type":"tool_use", "id":"toolu-test", "name":"Agent", "input":{"prompt":"private fixture"}});
    let completed = assistant(8, json!([tool]));
    let path = json_lines(
        root.path(),
        ".claude/projects/project/session.jsonl",
        &[
            assistant(2, json!([{"type":"text", "text":"private fixture"}])),
            completed.clone(),
            completed,
        ],
    );
    let dir = path.parent().unwrap().join("session/subagents");
    fs::create_dir_all(&dir).unwrap();
    symlink(&path, dir.join("linked.jsonl")).unwrap();

    let sources = adapters::discover_in(root.path());
    assert_eq!(sources.len(), 1);
    let store = Store::open(":memory:").unwrap();
    let report = store.refresh(&sources, Period::Day).unwrap();
    let row = row(&report, "claude-code", "claude-example");
    assert_eq!(row.period, "2026-01-05");
    assert_eq!(row.input, Some(17));
    assert_eq!(row.output, Some(8));
    assert_eq!(row.cached, Some(23));
    assert_eq!(row.reasoning, None);
    assert_eq!(row.tools, Some(1));
    assert_eq!(row.subagents, Some(1));
}

#[test]
fn gemini_current_records_and_legacy_checkpoints_share_usage_identity() {
    let root = tempdir().unwrap();
    let first = json!({
        "type":"gemini", "id":"gemini-message-1",
        "timestamp":"2026-01-06T10:00:00Z", "model":"gemini-example",
        "tokens":{"input":31,"output":7,"cached":4,"thoughts":2,"tool":89},
        "toolCalls":[{"id":"gemini-tool-1","name":"read_file","timestamp":"2026-01-06T10:00:10Z"}]
    });
    let second = json!({
        "type":"gemini", "id":"gemini-message-2",
        "timestamp":"2026-01-06T11:00:00Z", "model":"gemini-example",
        "tokens":{"input":8,"output":3}
    });
    let session_meta = json!({
        "sessionId":"gemini-child", "kind":"subagent", "startTime":"2026-01-06T10:00:00Z",
        "subagentMetadata":{"model":"gemini-example", "parentCallId":"gemini-agent-call"}
    });
    json_lines(
        root.path(),
        ".gemini/tmp/project/chats/session-current.jsonl",
        &[
            first.clone(),
            json!({"$set":{"messages":[first.clone(), second]}}),
            json!({"$patch":{"id":"gemini-message-1","content":"updated private fixture"}}),
        ],
    );
    json_lines(
        root.path(),
        ".gemini/tmp/project/chats/agents/agent-child.jsonl",
        &[session_meta],
    );
    file(
        root.path(),
        ".gemini/tmp/project/chats/session-old.json",
        json!({"sessionId":"gemini-old", "messages":[first]}).to_string(),
    );
    let store = Store::open(":memory:").unwrap();
    let report = store
        .refresh(&adapters::discover_in(root.path()), Period::Day)
        .unwrap();
    let row = row(&report, "gemini-cli", "gemini-example");
    assert_eq!(row.input, Some(39));
    assert_eq!(row.output, Some(10));
    assert_eq!(row.cached, None);
    assert_eq!(row.reasoning, None);
    assert_eq!(row.tools, Some(1));
    assert_eq!(row.subagents, Some(1));
}

#[test]
fn opencode_imports_sqlite_and_legacy_parts_once_and_leaves_source_read_only() {
    let root = tempdir().unwrap();
    let data = root.path().join(".local/share/opencode");
    let database = file(&data, "opencode.db", b"");
    let step = json!({"type":"step-finish", "tokens":{"input":20,"output":4,"reasoning":3,"cache":{"read":7}}});
    let tool = json!({"type":"tool","callID":"open-tool-id","tool":"task","state":{"output":"private fixture"}});
    let parent = json!({"role":"assistant","modelID":"open-model","tokens":{"input":999,"output":999},
        "parts":[],"content":"private fixture"});
    let at = 1_767_614_400_000_i64;

    let mut sqlite = Command::new("sqlite3")
        .args(["-batch", "-bail", "-init", "/dev/null", "--"])
        .arg(&database)
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .spawn()
        .unwrap();
    writeln!(
        sqlite.stdin.take().unwrap(),
        "CREATE TABLE message (id TEXT, data TEXT);
         CREATE TABLE part (id TEXT, message_id TEXT, time_created INTEGER, data TEXT);
         INSERT INTO message VALUES ('msg_open', '{parent}');
         INSERT INTO part VALUES ('prt_step', 'msg_open', {at}, '{step}'),
                                 ('prt_call', 'msg_open', {at}, '{tool}');"
    )
    .unwrap();
    assert!(sqlite.wait().unwrap().success());
    let before = fs::read(&database).unwrap();

    let mut legacy_message = parent;
    legacy_message["id"] = json!("msg_open");
    legacy_message["time"] = json!({"created": at});
    let mut legacy_step = step;
    legacy_step["id"] = json!("prt_step");
    legacy_step["messageID"] = json!("msg_open");
    file(
        &data,
        "storage/message/session/msg_open.json",
        legacy_message.to_string(),
    );
    file(
        &data,
        "storage/part/msg_open/prt_step.json",
        legacy_step.to_string(),
    );

    let store = Store::open(":memory:").unwrap();
    let report = store
        .refresh(&adapters::discover_in(root.path()), Period::Day)
        .unwrap();
    let row = row(&report, "opencode", "open-model");
    assert_eq!(row.input, Some(20));
    assert_eq!(row.output, Some(4));
    assert_eq!(row.cached, Some(7));
    assert_eq!(row.reasoning, Some(3));
    assert_eq!(row.tools, Some(1));
    assert_eq!(row.subagents, Some(1));
    assert_eq!(fs::read(&database).unwrap(), before);
    assert!(!data.join("opencode.db-shm").exists());
    assert!(!data.join("opencode.db-wal").exists());
}

#[test]
fn cli_requires_no_harness_or_private_data_to_smoke_test() {
    let binary = env!("CARGO_BIN_EXE_usagenlightening");
    let output = Command::new(binary)
        .arg("refresh")
        .env("USAGENLIGHTENING_DISABLE_DISCOVERY", "1")
        .env("USAGENLIGHTENING_DB", ":memory:")
        .output()
        .unwrap();
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    assert_eq!(output.stdout, b"{\"rows\":[]}\n");

    let error = Command::new(binary)
        .args(["report", "hour"])
        .env("USAGENLIGHTENING_DISABLE_DISCOVERY", "1")
        .env("USAGENLIGHTENING_DB", ":memory:")
        .output()
        .unwrap();
    assert!(!error.status.success());
    assert!(error.stdout.is_empty());
    assert!(!error.stderr.is_empty());
}

#[test]
fn aider_reads_exact_provider_export_and_ignores_unmarked_records() {
    let root = tempdir().unwrap();
    let completed = json!({
        "schema":"usagenlightening.aider.v1",
        "response_id":"aider-example-id",
        "timestamp":"2026-01-06T14:00:00Z",
        "model":"aider-example",
        "usage":{"prompt_tokens":777, "completion_tokens":29,
            "prompt_tokens_details":{"cached_tokens":14}}
    });
    json_lines(
        root.path(),
        "aider-usage.jsonl",
        &[
            completed.clone(),
            completed,
            json!({
                "timestamp":"2026-01-06T14:00:00Z", "model":"aider-example",
                "response_id":"unscoped-id", "usage":{"prompt_tokens":400,"completion_tokens":15}
            }),
        ],
    );
    let store = Store::open(":memory:").unwrap();
    let report = store
        .refresh(&adapters::discover_in(root.path()), Period::Day)
        .unwrap();
    let row = row(&report, "aider", "aider-example");
    assert_eq!(row.input, Some(777));
    assert_eq!(row.output, Some(29));
    assert_eq!(row.cached, Some(14));
    assert_eq!(row.reasoning, None);
    assert_eq!(row.tools, None);
    assert_eq!(row.subagents, None);
}

#[test]
fn existing_unrelated_database_stays_unchanged() {
    let root = tempdir().unwrap();
    let database = root.path().join("other.sqlite3");
    let status = Command::new("sqlite3")
        .args(["-batch", "-bail", "-init", "/dev/null", "--"])
        .arg(&database)
        .arg("CREATE TABLE unrelated (id INTEGER); INSERT INTO unrelated VALUES (42);")
        .status()
        .unwrap();
    assert!(status.success());
    fs::set_permissions(&database, fs::Permissions::from_mode(0o600)).unwrap();
    let before = fs::read(&database).unwrap();

    let store = Store::open(&database).unwrap();
    assert!(store.report(Period::Day).is_err());
    assert_eq!(fs::read(&database).unwrap(), before);
}

#[test]
fn concurrent_refreshes_commit_one_complete_copy() {
    let root = tempdir().unwrap();
    let database = root.path().join("usage.sqlite3");
    let moments = ["2026-01-06T12:00:00Z", "2026-01-06T12:00:01Z"];
    json_lines(
        root.path(),
        ".codex/sessions/rollout-fixture.jsonl",
        &[
            codex_record(moments[0], "session_meta", json!({"id":"parallel-id"})),
            codex_record(moments[0], "turn_context", json!({"model":"gpt-parallel"})),
            codex_usage(moments[1], 8, 4, token_state(8, 4)),
        ],
    );
    let child = || {
        Command::new(env!("CARGO_BIN_EXE_usagenlightening"))
            .arg("refresh")
            .env_remove("USAGENLIGHTENING_DISABLE_DISCOVERY")
            .env("USAGENLIGHTENING_HOME", root.path())
            .env("USAGENLIGHTENING_DB", &database)
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .unwrap()
    };
    let first = child();
    let second = child();
    for result in [
        first.wait_with_output().unwrap(),
        second.wait_with_output().unwrap(),
    ] {
        assert!(
            result.status.success(),
            "{}",
            String::from_utf8_lossy(&result.stderr)
        );
        let report: Report = serde_json::from_slice(&result.stdout).unwrap();
        assert_eq!(row(&report, "codex", "gpt-parallel").input, Some(8));
    }
    let stored = Store::open(&database).unwrap().report(Period::Day).unwrap();
    assert_eq!(stored.rows.len(), 1);
    assert_eq!(stored.rows[0].input, Some(8));
}
