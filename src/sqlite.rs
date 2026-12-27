// SPDX-License-Identifier: GPL-3.0-only

use std::fs::{DirBuilder, OpenOptions};
use std::io::{ErrorKind, Write};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt, PermissionsExt};
use std::path::Path;
use std::process::{Command, Stdio};
use std::thread;

use anyhow::{Context, Result, ensure};
use serde::de::DeserializeOwned;

pub(crate) fn prepare_path(path: &Path) -> Result<()> {
    if path == Path::new(":memory:") {
        return Ok(());
    }
    let path = std::path::absolute(path).context("could not resolve the usage database path")?;
    let parent = path
        .parent()
        .context("the usage database needs a file path")?;
    DirBuilder::new()
        .recursive(true)
        .mode(0o700)
        .create(parent)
        .context("could not create the usage database directory")?;
    let file = match OpenOptions::new()
        .write(true)
        .create_new(true)
        .mode(0o600)
        .open(&path)
    {
        Ok(file) => file,
        Err(error) if error.kind() == ErrorKind::AlreadyExists => OpenOptions::new()
            .read(true)
            .custom_flags(libc::O_NOFOLLOW | libc::O_NONBLOCK)
            .open(&path)
            .context("could not open the usage database")?,
        Err(error) => return Err(error).context("could not create the usage database"),
    };
    let details = file
        .metadata()
        .context("could not inspect the usage database")?;
    ensure!(details.is_file(), "usage database must be a regular file");
    ensure!(
        details.permissions().mode() & 0o077 == 0,
        "usage database permissions must be private (0600)"
    );
    Ok(())
}

pub(crate) fn query<T: DeserializeOwned>(
    path: &Path,
    sql: &str,
    read_only: bool,
) -> Result<Vec<T>> {
    let mut sqlite = Command::new("sqlite3");
    sqlite.args(["-batch", "-bail", "-safe", "-json", "-init", "/dev/null"]);
    if read_only {
        sqlite.arg("-readonly");
    }
    let ordinary_path;
    let path = if path == Path::new(":memory:") || read_only {
        path
    } else {
        ordinary_path = std::path::absolute(path).context("could not resolve database path")?;
        &ordinary_path
    };
    let program_path = std::env::var_os("PATH");
    sqlite.env_clear();
    if let Some(program_path) = program_path {
        sqlite.env("PATH", program_path);
    }
    let mut child = sqlite
        .args(["-cmd", ".timeout 5000", "--"])
        .arg(path)
        .env("LC_ALL", "C")
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .context("could not start sqlite3")?;
    let mut stdin = child.stdin.take().context("could not open sqlite3 input")?;
    let (output, written) = thread::scope(|scope| {
        let writer = scope.spawn(move || {
            stdin.write_all(b"PRAGMA trusted_schema = OFF; PRAGMA temp_store = MEMORY;\n")?;
            stdin.write_all(sql.as_bytes())
        });
        let output = child
            .wait_with_output()
            .context("could not read sqlite3 result");
        let written = writer
            .join()
            .map_err(|_| anyhow::anyhow!("could not write sqlite3 query"))?;
        Ok::<_, anyhow::Error>((output?, written))
    })?;
    ensure!(
        output.status.success(),
        "sqlite3 could not complete the query"
    );
    written.context("could not write sqlite3 query")?;
    if output.stdout.is_empty() {
        return Ok(Vec::new());
    }
    serde_json::from_slice(&output.stdout).context("sqlite3 returned invalid report data")
}
