"""Exercise the release delegation and the conservative PR native gate."""
import subprocess
import unittest
from unittest.mock import Mock

from ci_native_apk_scope import needs_native

BASE, HEAD = "a" * 40, "b" * 40


class NativeApkScopeTest(unittest.TestCase):
    def test_untagged_main_delegates_to_signed_release(self):
        git = Mock(side_effect=["", ""])
        self.assertFalse(needs_native("push", "", HEAD, "", git))
        self.assertEqual(git.call_args_list[0].args, ("fetch", "--force", "--tags"))
        self.assertEqual(git.call_args_list[1].args,
                         ("tag", "--points-at", HEAD, "--list", "v[0-9]*"))

    def test_already_released_main_retains_debug(self):
        git = Mock(side_effect=["", "v1.0.51\n"])
        self.assertTrue(needs_native("push", "", HEAD, "", git))

    def test_tag_check_failure_retains_debug(self):
        error = subprocess.CalledProcessError(1, "git")
        for responses in ([error], ["", error]):
            with self.subTest(responses=responses):
                self.assertTrue(needs_native("push", "", HEAD, "", Mock(side_effect=responses)))

    def test_native_prs_keep_debug_and_renames_keep_both_paths(self):
        for path in ("android/a", "android-res/a", "assets/a", "scripts/a",
                     ".github/gradle/a", ".github/workflows/a", "pubspec.yaml"):
            with self.subTest(path=path):
                git = Mock(side_effect=["", f"{path}\0docs/a\0"])
                self.assertTrue(needs_native("pull_request", BASE, HEAD, "", git))
                self.assertIn("--no-renames", git.call_args.args)

    def test_dart_only_pr_skips_debug(self):
        git = Mock(side_effect=["", "lib/main.dart\0test/a.dart\0"])
        self.assertFalse(needs_native("pull_request", BASE, HEAD, "", git))

    def test_missing_history_fetches_exact_base_or_fails_safe(self):
        error = subprocess.CalledProcessError(1, "git")
        git = Mock(side_effect=[error, "", "lib/main.dart\0"])
        self.assertFalse(needs_native("pull_request", BASE, HEAD, "", git))
        self.assertEqual(git.call_args_list[1].args,
                         ("fetch", "--no-tags", "--depth=1", "origin", BASE))
        self.assertTrue(needs_native("pull_request", BASE, HEAD, "",
                                     Mock(side_effect=[error, error])))
        self.assertTrue(needs_native("pull_request", BASE, HEAD, "",
                                     Mock(side_effect=["", error])))

    def test_manual_and_unknown_inputs(self):
        self.assertFalse(needs_native("workflow_dispatch", "", HEAD, "false"))
        self.assertTrue(needs_native("workflow_dispatch", "", HEAD, "true"))
        self.assertTrue(needs_native("unknown", BASE, HEAD, ""))
        self.assertTrue(needs_native("push", "", "", ""))
        self.assertTrue(needs_native("pull_request", "", HEAD, ""))
