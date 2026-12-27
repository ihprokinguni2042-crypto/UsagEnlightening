// SPDX-License-Identifier: GPL-3.0-only

use std::env;
use std::io::{self, Write};
use std::path::PathBuf;
use std::process::ExitCode;

use anyhow::{Context, Result, bail};
use usagenlightening::{Period, Store, adapters};

const USAGE: &str = "Usage: usagenlightening refresh|report [day|week|month]";

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("usagenlightening: {error}");
            ExitCode::FAILURE
        }
    }
}

fn run() -> Result<()> {
    let mut args = env::args_os().skip(1);
    let command = args.next().context(USAGE)?;
    if args.len() == 0 {
        if command == "--help" || command == "-h" {
            println!("{USAGE}");
            return Ok(());
        }
        if command == "--version" {
            println!("usagenlightening {}", env!("CARGO_PKG_VERSION"));
            return Ok(());
        }
    }
    if (command != "refresh" && command != "report") || args.len() > 1 {
        bail!(USAGE);
    }
    let period = match args.next() {
        Some(value) => value
            .to_str()
            .context("period must be day, week, or month")?
            .parse()?,
        None => Period::default(),
    };

    let store = Store::open(database_path()?)?;
    let report = if command == "refresh" {
        store.refresh(&adapters::discover(), period)?
    } else {
        store.report(period)?
    };
    let mut stdout = io::stdout().lock();
    serde_json::to_writer(&mut stdout, &report)?;
    writeln!(stdout)?;
    Ok(())
}

fn database_path() -> Result<PathBuf> {
    if let Some(path) = env::var_os("USAGENLIGHTENING_DB").filter(|value| !value.is_empty()) {
        return Ok(path.into());
    }
    let state = env::var_os("XDG_STATE_HOME")
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .filter(|path| path.is_absolute())
        .or_else(|| {
            env::var_os("HOME")
                .filter(|value| !value.is_empty())
                .map(|home| PathBuf::from(home).join(".local/state"))
        })
        .context("set USAGENLIGHTENING_DB or a home directory")?;
    Ok(state.join("usagenlightening/usage.sqlite3"))
}
