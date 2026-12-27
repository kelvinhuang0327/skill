#!/usr/bin/env python3
"""Portable synthetic-repository tests for automatic worktree reclaim."""
from __future__ import annotations

import unittest

from test_auto_worktree_reclaim_v1 import (
    test_ac02_no_preauthorization_or_ownership,
    test_ac03_unmerged_or_research_preserved,
    test_ac05_dirty_locked_and_active_preserved,
    test_ac09_historical_and_main_repo_preserved,
    test_ac08_concurrent_duplicate_close_has_one_winner,
    test_scoped_create_uses_target_identity_and_preserves_conflicts,
)


class PortableWorktreeReclaimTests(unittest.TestCase):
    """Cases that use only isolated Git fixtures and need no macOS services."""

    def test_scoped_create_uses_target_identity_and_preserves_conflicts(self) -> None:
        test_scoped_create_uses_target_identity_and_preserves_conflicts()

    def test_ac02_no_preauthorization_or_ownership(self) -> None:
        test_ac02_no_preauthorization_or_ownership()

    def test_ac03_unmerged_or_research_preserved(self) -> None:
        test_ac03_unmerged_or_research_preserved()

    def test_ac05_dirty_locked_and_active_preserved(self) -> None:
        test_ac05_dirty_locked_and_active_preserved()

    def test_ac09_historical_and_main_repo_preserved(self) -> None:
        test_ac09_historical_and_main_repo_preserved()

    def test_ac08_concurrent_duplicate_close_has_one_winner(self) -> None:
        test_ac08_concurrent_duplicate_close_has_one_winner()


if __name__ == "__main__":
    unittest.main(verbosity=2)
