# SPDX-License-Identifier: GPL-3.0-only
"""Start Aider with an opt-in, local-only LiteLLM usage callback."""

import hashlib
import json
import os
import stat
import sys
from datetime import datetime, timezone


def counter(value):
    return value if type(value) is int and 0 <= value <= 10**12 else None


def capture(path, response, ended_at):
    response_id = getattr(response, "id", None)
    usage = getattr(response, "usage", None)
    if not isinstance(response_id, str) or not response_id or usage is None:
        return
    if not isinstance(ended_at, datetime):
        return

    prompt = counter(getattr(usage, "prompt_tokens", None))
    completion = counter(getattr(usage, "completion_tokens", None))
    if prompt is None and completion is None:
        return

    cached = getattr(usage, "prompt_tokens_details", None)
    reasoning = getattr(usage, "completion_tokens_details", None)
    model = getattr(response, "model", None)
    if not valid_model(model):
        model = None
    row = {
        "schema": "usagenlightening.aider.v1",
        "response_id": hashlib.sha256(response_id.encode()).hexdigest(),
        "timestamp": ended_at.astimezone(timezone.utc).isoformat(),
        "model": model,
        "usage": {
            "prompt_tokens": prompt,
            "completion_tokens": completion,
            "prompt_tokens_details": {"cached_tokens": counter(getattr(cached, "cached_tokens", None))},
            "completion_tokens_details": {
                "reasoning_tokens": counter(getattr(reasoning, "reasoning_tokens", None)),
            },
        },
    }

    fd = os.open(path, os.O_CREAT | os.O_APPEND | os.O_WRONLY | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
    with os.fdopen(fd, "a", encoding="utf-8") as sink:
        meta = os.fstat(sink.fileno())
        if not stat.S_ISREG(meta.st_mode) or meta.st_mode & 0o077:
            raise OSError("usage export must be a private regular file")
        sink.write(json.dumps(row, separators=(",", ":")) + "\n")


def valid_model(model):
    return (
        isinstance(model, str)
        and 0 < len(model) <= 100
        and model.isascii()
        and "://" not in model
        and all(char.isalnum() or char in "-_./:@+" for char in model)
        and not any(
            part.lower().startswith(("sk-", "ghp_", "github_pat_", "xox", "aiza", "akia"))
            for part in model.split("/")
        )
    )


def main():
    import litellm
    from aider.main import main as aider_main

    path = os.environ.get("USAGENLIGHTENING_AIDER_USAGE")
    if not path:
        raise SystemExit("Set USAGENLIGHTENING_AIDER_USAGE to a private local file.")

    def on_success(kwargs, response, _start_time, end_time):
        if kwargs.get("stream") or kwargs.get("cache_hit"):
            return
        try:
            capture(path, response, end_time)
        except OSError:
            print("UsagEnlightening could not write the Aider usage file.", file=sys.stderr)

    litellm.success_callback.append(on_success)
    return aider_main([*sys.argv[1:], "--no-stream"])


if __name__ == "__main__":
    raise SystemExit(main())
