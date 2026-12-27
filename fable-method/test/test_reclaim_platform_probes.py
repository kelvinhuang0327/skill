#!/usr/bin/env python3
"""Portable unit coverage for reclaim's lsof and scheduler ownership probes."""
from __future__ import annotations

import os
import sys
import unittest
from pathlib import Path
from subprocess import CompletedProcess
from unittest.mock import call, patch

HELPER_DIR = Path(__file__).resolve().parent.parent / "scripts"
sys.path.insert(0, str(HELPER_DIR))

import fable_artifact_controls as helper
from fable_artifact_controls import ControlError


class ReclaimPlatformProbeTests(unittest.TestCase):
    def test_lsof_field_output_groups_multiple_processes_and_ignores_bad_pid(self) -> None:
        entries = helper._parse_lsof_output(
            "p101\ncworker\nfcwd\nn/tmp/worktree\npinvalid\np202\ncruby\nf3\nn/tmp/worktree/file\n"
        )

        self.assertEqual(
            [
                {"pid": 101, "command": "worker", "files": [("f", "cwd"), ("n", "/tmp/worktree")]},
                {"pid": 202, "command": "ruby", "files": [("f", "3"), ("n", "/tmp/worktree/file")]},
            ],
            entries,
        )

    def test_missing_lsof_fails_closed_without_running_git_or_process_scan(self) -> None:
        with patch.object(helper.shutil, "which", return_value=None), patch.object(helper, "git") as git:
            with self.assertRaisesRegex(ControlError, "lsof is unavailable"):
                helper._check_no_open_files(Path("/tmp/reclaim-probe-worktree"))
        git.assert_not_called()

    def test_empty_lsof_result_allows_a_closed_worktree(self) -> None:
        result = CompletedProcess(["/fake/lsof"], 1, "", "")
        with (
            patch.object(helper.shutil, "which", return_value="/fake/lsof"),
            patch.object(helper, "git"),
            patch.object(helper.subprocess, "run", return_value=result) as run,
            patch.object(helper, "_get_ancestor_pids") as ancestors,
        ):
            helper._check_no_open_files(Path("/tmp/reclaim-probe-worktree"))

        run.assert_called_once()
        ancestors.assert_not_called()

    def test_external_process_from_lsof_output_blocks_closure(self) -> None:
        worktree = Path("/tmp/reclaim-probe-worktree")
        result = CompletedProcess(
            ["/fake/lsof"],
            0,
            "p4242\ncworker\nf4\nn/tmp/reclaim-probe-worktree/file\n",
            "",
        )
        with (
            patch.object(helper.shutil, "which", return_value="/fake/lsof"),
            patch.object(helper, "git"),
            patch.object(helper.subprocess, "run", return_value=result),
            patch.object(helper, "_get_ancestor_pids", return_value=set()),
        ):
            with self.assertRaisesRegex(ControlError, "active external process \(worker, pid 4242\)"):
                helper._check_no_open_files(worktree)

    def test_own_ancestor_cwd_in_worktree_blocks_closure(self) -> None:
        worktree = Path("/tmp/reclaim-probe-worktree")
        ancestor_pid = os.getpid() + 100_000
        result = CompletedProcess(["/fake/lsof"], 0, f"p{ancestor_pid}\nczsh\nfcwd\n", "")
        with (
            patch.object(helper.shutil, "which", return_value="/fake/lsof"),
            patch.object(helper, "git"),
            patch.object(helper.subprocess, "run", return_value=result),
            patch.object(helper, "_get_ancestor_pids", return_value={ancestor_pid}),
        ):
            with self.assertRaisesRegex(ControlError, "own shell working directory is inside the worktree"):
                helper._check_no_open_files(worktree)

    def test_scheduler_probe_checks_all_launch_domains_and_accepts_missing_crontab(self) -> None:
        worktree = Path("/tmp/reclaim-probe-worktree")
        observed: list[list[str]] = []

        def run(command: list[str], **_kwargs: object) -> CompletedProcess[str]:
            observed.append(command)
            if command[0] == "/fake/crontab":
                return CompletedProcess(command, 1, "", "no crontab for test-user\n")
            return CompletedProcess(command, 0, "no binding\n", "")

        with (
            patch.object(helper.os, "getuid", return_value=501),
            patch.object(helper.shutil, "which", side_effect={"launchctl": "/fake/launchctl", "crontab": "/fake/crontab"}.get),
            patch.object(helper.subprocess, "run", side_effect=run),
        ):
            helper._assert_scheduler_unbound(worktree)

        self.assertEqual(
            [
                call(["/fake/launchctl", "print", "gui/501"]),
                call(["/fake/launchctl", "print", "user/501"]),
                call(["/fake/launchctl", "print", "system"]),
                call(["/fake/crontab", "-l"]),
            ],
            [call(command) for command in observed],
        )

    def test_scheduler_probe_rejects_a_worktree_bound_to_launchd_or_cron(self) -> None:
        worktree = Path("/tmp/reclaim-probe-worktree")
        launchd_result = CompletedProcess(["/fake/launchctl"], 0, f"job: {worktree}\n", "")
        with (
            patch.object(helper.os, "getuid", return_value=501),
            patch.object(helper.shutil, "which", side_effect={"launchctl": "/fake/launchctl", "crontab": "/fake/crontab"}.get),
            patch.object(helper.subprocess, "run", return_value=launchd_result),
        ):
            with self.assertRaisesRegex(ControlError, "loaded launchd job is bound to the worktree"):
                helper._assert_scheduler_unbound(worktree)

        def run(command: list[str], **_kwargs: object) -> CompletedProcess[str]:
            if command[0] == "/fake/crontab":
                return CompletedProcess(command, 0, f"0 * * * * cd {worktree} && run\n", "")
            return CompletedProcess(command, 0, "no binding\n", "")

        with (
            patch.object(helper.os, "getuid", return_value=501),
            patch.object(helper.shutil, "which", side_effect={"launchctl": "/fake/launchctl", "crontab": "/fake/crontab"}.get),
            patch.object(helper.subprocess, "run", side_effect=run),
        ):
            with self.assertRaisesRegex(ControlError, "cron entry is bound to the worktree"):
                helper._assert_scheduler_unbound(worktree)

    def test_missing_launchctl_or_crontab_fails_closed(self) -> None:
        worktree = Path("/tmp/reclaim-probe-worktree")
        with patch.object(helper.shutil, "which", return_value=None):
            with self.assertRaisesRegex(ControlError, "launchctl is unavailable"):
                helper._assert_scheduler_unbound(worktree)

        def only_launchctl(command: str) -> str | None:
            return "/fake/launchctl" if command == "launchctl" else None

        with (
            patch.object(helper.os, "getuid", return_value=501),
            patch.object(helper.shutil, "which", side_effect=only_launchctl),
            patch.object(helper.subprocess, "run", return_value=CompletedProcess([], 0, "", "")),
        ):
            with self.assertRaisesRegex(ControlError, "crontab is unavailable"):
                helper._assert_scheduler_unbound(worktree)


if __name__ == "__main__":
    unittest.main()
