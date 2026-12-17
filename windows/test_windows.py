"""Run: python windows\\test_windows.py  (uses a temporary home; touches nothing of yours)."""

import json
import os
import re
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
TMP = tempfile.mkdtemp()
os.environ.update(USERPROFILE=TMP, HOME=TMP, LOCALAPPDATA=str(Path(TMP) / "local"), AGENTPETS_LANG="en",
                  PYTHONDONTWRITEBYTECODE="1")
sys.path.insert(0, str(HERE))

import engine  # noqa: E402
import i18n  # noqa: E402
import looks  # noqa: E402

BUSY = {"busy": False, "count": 1}


class EngineTest(unittest.TestCase):
    def setUp(self):
        self.engine = engine.Engine(HERE / "agent-pets-report.py")
        self.alerts = []
        self.engine.on_alert = lambda snap, strong: self.alerts.append((snap["state"], strong))

    def status(self, state, age=0, agent="codex"):
        engine.write_json(engine.STATUS_DIR / f"{agent}.json",
                          {"agent": agent, "state": state, "updatedAt": time.time() - age})

    def resolve(self, process=BUSY):
        return self.engine.resolve("codex", process, {}, time.time())["state"]

    def test_states(self):
        for state, age, process, expected in (
                ("working", 0, BUSY, "working"), ("working", 200, BUSY, "stuck"), ("working", 200, None, "offline"),
                ("waiting_reply", 5, BUSY, "waiting_reply"), ("waiting_reply", 1000, BUSY, "idle"),
                ("approval", 5, None, "approval"), ("approval", 2000, BUSY, "idle")):
            self.status(state, age)
            self.assertEqual(self.resolve(process), expected, (state, age))

    def test_alert_once_then_ack(self):
        self.status("approval")
        self.engine.config["pets"]["codex"]["enabled"] = True
        self.resolve()
        self.resolve()
        self.assertEqual(self.alerts, [("approval", True)])
        self.engine.acknowledge("codex")
        self.assertEqual(json.loads((engine.STATUS_DIR / "codex.json").read_text())["state"], "idle")

    def test_quota_drops_expired_windows(self):
        engine.write_json(engine.QUOTA_DIR / "codex.json", {"windows": [{"label": "5h", "percent": 1, "resetsAt": 1}]})
        self.assertIsNone(engine.read_quota("codex"))


class ArtAndStringsTest(unittest.TestCase):
    def test_every_sprite(self):
        for agent in engine.AGENTS:
            for state in engine.STATE_COLORS:
                for accessory in looks.ACCESSORIES:
                    grid = looks.grid(agent, state, 1, accessory)
                    self.assertEqual((len(grid), {len(r) for r in grid}), (16, {16}), (agent, state))
                self.assertTrue(looks.palette(agent, "gold", state))

    def test_sixteen_languages_complete(self):
        english = i18n.load("en")
        self.assertEqual(len(i18n.LANGUAGES), 16)
        for code in i18n.LANGUAGES:
            table = i18n.load(code)
            self.assertEqual(set(table), set(english), code)
            for key, text in table.items():
                self.assertEqual(sorted(re.findall(r"\{\w+\}", text)), sorted(re.findall(r"\{\w+\}", english[key])),
                                 (code, key))


class ReporterTest(unittest.TestCase):
    def test_hook_writes_translated_status(self):
        env = dict(os.environ, AGENTPETS_LANG="ja")
        body = json.dumps({"hook_event_name": "PreToolUse", "tool_name": "Bash", "session_id": "s", "cwd": "C:/x/proj"})
        subprocess.run([sys.executable, str(HERE / "agent-pets-report.py"), "--hook", "claude", "PreToolUse"],
                       input=body.encode(), env=env, check=True)
        data = json.loads((engine.STATUS_DIR / "claude_cli.json").read_text(encoding="utf-8"))
        self.assertEqual((data["state"], data["task"]), ("working", "実行中：Bash"))


if __name__ == "__main__":
    unittest.main()
