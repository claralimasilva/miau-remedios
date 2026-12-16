"""Tests for scripts/generate_changelog.py. Run: python3 -m unittest discover -s scripts"""
from __future__ import annotations

import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate_changelog as gc  # noqa: E402

SCRIPT = Path(__file__).resolve().parent / "generate_changelog.py"

OLD = """# Changelog

## [Não lançado]

- Frequências semanais e mensais.
- Loja com novas temáticas.

## [1.0.35] - 2026-12-10

### Documentação

- Atualiza changelog v1.0.34 [skip ci]
"""


class SplitUnreleasedTest(unittest.TestCase):
    def test_extracts_items_and_empties_section(self):
        body, emptied = gc.split_unreleased(OLD)
        self.assertIn("Frequências semanais", body)
        self.assertNotIn("Frequências", emptied)
        self.assertIn("## [Não lançado]\n\n## [1.0.35]", emptied)

    def test_missing_section(self):
        body, same = gc.split_unreleased("# Changelog\n\n## [1.0.0] - x\n")
        self.assertEqual(body, "")
        self.assertEqual(same, "# Changelog\n\n## [1.0.0] - x\n")


class CommitNotesTest(unittest.TestCase):
    def test_only_user_facing_commits(self):
        notes = gc.commit_notes([
            "feat: lembrete mensal",
            "fix(widget): dose duplicada",
            "style: format Dart source",
            "ci: cache gradle",
            "test: cobrir ciclos",
            "chore: criar pasta",
            "Add files via upload",
            "docs: atualiza changelog v1.0.35 [skip ci]",
        ])
        self.assertIn("- Lembrete mensal", notes)
        self.assertIn("- Dose duplicada", notes)
        for internal in ("format", "cache", "cobrir", "pasta", "upload", "changelog"):
            self.assertNotIn(internal, notes)

    def test_duplicate_subjects_are_collapsed(self):
        notes = gc.commit_notes([
            "feat: login central", "feat(auth): Login  central",
            "fix: login central", "fix: corrigir alarme",
        ])
        self.assertEqual(notes.lower().count("login central"), 1)
        self.assertIn("Corrigir alarme", notes)

    def test_nothing_user_facing(self):
        self.assertEqual(gc.commit_notes(["style: x", "ci: y"]), "")


class BuildChangelogTest(unittest.TestCase):
    def test_unreleased_becomes_version_section(self):
        body, _ = gc.split_unreleased(OLD)
        updated, section = gc.build_changelog(OLD, "1.0.36", body, "URL", "2026-12-20")
        self.assertTrue(updated.startswith("# Changelog\n\n## [Não lançado]\n\n## [1.0.36] - 2026-12-20"))
        self.assertEqual(updated.count("Frequências semanais"), 1)
        self.assertIn("## [1.0.35]", updated)
        self.assertIn("Frequências semanais", section)
        self.assertIn("[Comparação completa](URL)", section)

    def test_manual_duplicate_bullets_are_collapsed(self):
        _, section = gc.build_changelog(OLD, "1.0.36", "- Login central\n- login  central\n- Outra novidade", "URL", "d")
        self.assertEqual(section.lower().count("login central"), 1)
        self.assertIn("Outra novidade", section)

    def test_generic_note_when_empty(self):
        _, section = gc.build_changelog("# Changelog\n\n", "1.0.36", "", "URL", "2026-12-20")
        self.assertIn(gc.GENERIC_NOTE, section)

    def test_rerun_replaces_same_version(self):
        first, _ = gc.build_changelog(OLD, "1.0.36", "- A", "URL", "d")
        second, _ = gc.build_changelog(first, "1.0.36", "- B", "URL", "d")
        self.assertEqual(second.count("## [1.0.36]"), 1)
        self.assertIn("- B", second)
        self.assertNotIn("- A\n", second)


class EndToEndTest(unittest.TestCase):
    def git(self, *args, cwd):
        subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True,
                       env={**os.environ, "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t",
                            "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@t"})

    def run_script(self, changelog: str, subjects: list[str]) -> tuple[str, str]:
        with tempfile.TemporaryDirectory() as tmp:
            self.git("init", "-q", cwd=tmp)
            Path(tmp, "CHANGELOG.md").write_text(changelog, encoding="utf-8")
            self.git("add", ".", cwd=tmp)
            self.git("commit", "-q", "-m", "base", cwd=tmp)
            self.git("tag", "v1.0.35", cwd=tmp)
            for subject in subjects:
                self.git("commit", "-q", "--allow-empty", "-m", subject, cwd=tmp)
            head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=tmp, text=True).strip()
            subprocess.run([sys.executable, str(SCRIPT), "--base-tag", "v1.0.35",
                            "--head-sha", head, "--version", "1.0.36"], cwd=tmp, check=True)
            return (Path(tmp, "CHANGELOG.md").read_text(encoding="utf-8"),
                    Path(tmp, "release-notes.md").read_text(encoding="utf-8"))

    def test_uses_unreleased_and_ignores_commits(self):
        changelog, notes = self.run_script(OLD, ["style: format Dart source", "feat: interno"])
        self.assertIn("Loja com novas temáticas", notes)
        self.assertNotIn("format Dart", notes)
        self.assertNotIn("interno", notes)
        self.assertIn("## [Não lançado]\n\n## [1.0.36]", changelog)

    def test_falls_back_to_user_facing_commits(self):
        _, notes = self.run_script("# Changelog\n\n## [Não lançado]\n\n", [
            "fix: alarme no fuso do aparelho", "chore: x", "Add files via upload"])
        self.assertIn("Alarme no fuso do aparelho", notes)
        self.assertNotIn("upload", notes)


if __name__ == "__main__":
    unittest.main()
