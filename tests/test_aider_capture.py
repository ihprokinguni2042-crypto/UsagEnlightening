# SPDX-License-Identifier: GPL-3.0-only

import importlib.util
import json
import os
import sys
import tempfile
import unittest
from datetime import datetime, timezone
from pathlib import Path
from types import ModuleType, SimpleNamespace
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[1] / "src/adapters/aider_capture.py"
SPEC = importlib.util.spec_from_file_location("aider_capture", SCRIPT)
CAPTURE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CAPTURE)


class AiderCaptureTests(unittest.TestCase):
    def test_writes_normalized_provider_usage(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "usage.jsonl"
            response = SimpleNamespace(
                id="response-fixture-id",
                model="aider-test-model",
                usage=SimpleNamespace(
                    prompt_tokens=31,
                    completion_tokens=6,
                    prompt_tokens_details=SimpleNamespace(cached_tokens=4),
                ),
                choices=[{"message": "fixture-private-conversation"}],
            )
            when = datetime(2026, 1, 4, 12, 0, tzinfo=timezone.utc)
            CAPTURE.capture(path, response, when)
            export = path.read_text()
            row = json.loads(export)

            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            self.assertEqual(row["timestamp"], "2026-01-04T12:00:00+00:00")
            self.assertEqual(row["model"], "aider-test-model")
            self.assertEqual(row["usage"]["prompt_tokens"], 31)
            self.assertEqual(row["usage"]["prompt_tokens_details"]["cached_tokens"], 4)
            self.assertIsNone(row["usage"]["completion_tokens_details"]["reasoning_tokens"])
            self.assertNotIn("response-fixture-id", export)
            self.assertNotIn("fixture-private-conversation", export)

    def test_wrapper_registers_callback_and_passes_aider_arguments(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "usage.jsonl"
            when = datetime(2026, 1, 4, 12, 0, tzinfo=timezone.utc)
            provider_response = SimpleNamespace(
                id="response-fixture-id",
                model="aider-test-model",
                usage=SimpleNamespace(prompt_tokens=18, completion_tokens=7),
            )
            litellm = ModuleType("litellm")
            litellm.success_callback = []
            aider = ModuleType("aider")
            entrypoint = ModuleType("aider.main")

            def run(args):
                self.assertEqual(args, ["--model", "test-model", "--no-stream"])
                (callback,) = litellm.success_callback
                callback({"stream": True}, provider_response, when, when)
                callback({"cache_hit": True}, provider_response, when, when)
                self.assertFalse(path.exists())
                callback({"stream": False}, provider_response, when, when)
                return 0

            entrypoint.main = run
            with (
                patch.dict(sys.modules, {"litellm": litellm, "aider": aider, "aider.main": entrypoint}),
                patch.dict(os.environ, {"USAGENLIGHTENING_AIDER_USAGE": str(path)}),
                patch.object(sys, "argv", [str(SCRIPT), "--model", "test-model"]),
            ):
                self.assertEqual(CAPTURE.main(), 0)
            self.assertEqual(json.loads(path.read_text())["usage"]["completion_tokens"], 7)


if __name__ == "__main__":
    unittest.main()
