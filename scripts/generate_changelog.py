#!/usr/bin/env python3
"""Generate the user-facing release notes for a new version.

The "## [Não lançado]" section of CHANGELOG.md is the source of truth: its
items become the notes of the released version and the section is emptied.
When it is empty, only user-facing commit subjects (feat/fix/perf) are used;
internal commits (style, ci, test, chore, build, docs, uploads) never reach
users. If nothing user-facing remains, a generic line is written instead.
"""
from __future__ import annotations

import argparse
import re
import subprocess
from datetime import date
from pathlib import Path

UNRELEASED_HEADING = "## [Não lançado]"
GENERIC_NOTE = "Melhorias internas e correções de estabilidade."
REPOSITORY_URL = "https://github.com/claralimasilva/miau-remedios"

USER_FACING = [
    ("Novidades", re.compile(r"^(?:feat|feature)(?:\([^)]*\))?!?:\s*", re.I)),
    ("Correções", re.compile(r"^(?:fix|bugfix)(?:\([^)]*\))?!?:\s*", re.I)),
    ("Desempenho", re.compile(r"^(?:perf|performance)(?:\([^)]*\))?!?:\s*", re.I)),
]

_UNRELEASED_RE = re.compile(
    r"^## \[(?:Não lançado|Unreleased)\][^\n]*\n(?P<body>.*?)(?=^## \[|\Z)",
    re.MULTILINE | re.DOTALL,
)


def run(*args: str) -> str:
    return subprocess.check_output(args, text=True).strip()


def split_unreleased(changelog: str) -> tuple[str, str]:
    """Return (unreleased body, changelog with an empty unreleased section)."""
    match = _UNRELEASED_RE.search(changelog)
    if not match:
        return "", changelog
    body = match.group("body").strip()
    emptied = (
        changelog[: match.start()]
        + UNRELEASED_HEADING
        + "\n\n"
        + changelog[match.end():].lstrip("\n")
    )
    return body, emptied


def commit_notes(subjects: list[str]) -> str:
    groups: dict[str, list[str]] = {}
    seen: set[str] = set()
    for subject in subjects:
        message = subject.strip()
        for name, pattern in USER_FACING:
            match = pattern.match(message)
            if match:
                clean = message[match.end():].strip()
                key = " ".join(clean.split()).casefold()
                if clean and key not in seen:
                    seen.add(key)
                    groups.setdefault(name, []).append(clean[:1].upper() + clean[1:])
                break
    lines: list[str] = []
    for name, _ in USER_FACING:
        entries = groups.get(name)
        if entries:
            lines.extend([f"### {name}", ""])
            lines.extend(f"- {entry}" for entry in entries)
            lines.append("")
    return "\n".join(lines).strip()


def deduplicate_notes(notes: str) -> str:
    """Keep the first occurrence of each top-level bullet in release notes."""
    seen: set[str] = set()
    lines: list[str] = []
    for line in notes.splitlines():
        match = re.match(r"^[-*+]\s+(.+)$", line)
        if match:
            key = " ".join(match.group(1).split()).casefold()
            if key in seen:
                continue
            seen.add(key)
        lines.append(line)
    return "\n".join(lines)


def build_changelog(
    existing: str, version: str, notes: str, compare_url: str, today: str
) -> tuple[str, str]:
    """Insert the version section and return (changelog, release notes)."""
    notes = deduplicate_notes(notes).strip() or f"- {GENERIC_NOTE}"
    section = (
        f"## [{version}] - {today}\n\n{notes}\n\n"
        f"[Comparação completa]({compare_url})\n"
    )
    _, existing = split_unreleased(existing)
    # Re-running for the same version replaces its section.
    existing = re.sub(
        rf"^## \[{re.escape(version)}\][^\n]*\n.*?(?=^## \[|\Z)",
        "",
        existing,
        flags=re.MULTILINE | re.DOTALL,
    )
    header = "# Changelog\n\n"
    body = existing[len(header):] if existing.startswith(header) else existing
    body = body.lstrip("\n")
    if body.startswith(UNRELEASED_HEADING):
        rest = body[len(UNRELEASED_HEADING):].lstrip("\n")
        body = f"{UNRELEASED_HEADING}\n\n{section}\n{rest}"
    else:
        body = f"{UNRELEASED_HEADING}\n\n{section}\n{body}"
    return header + body.rstrip() + "\n", section


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--base-tag", required=True)
    parser.add_argument("--head-sha", required=True)
    parser.add_argument("--version", required=True)
    args = parser.parse_args()

    changelog_path = Path("CHANGELOG.md")
    existing = (
        changelog_path.read_text(encoding="utf-8")
        if changelog_path.exists()
        else "# Changelog\n\n"
    )
    unreleased, _ = split_unreleased(existing)
    notes = unreleased
    if not notes:
        subjects = run(
            "git", "log", "--no-merges", "--reverse", "--format=%s",
            f"{args.base_tag}..{args.head_sha}",
        ).splitlines()
        notes = commit_notes(subjects)

    compare_url = f"{REPOSITORY_URL}/compare/{args.base_tag}...{args.head_sha}"
    updated, section = build_changelog(
        existing, args.version, notes, compare_url, date.today().isoformat()
    )
    changelog_path.write_text(updated, encoding="utf-8")
    Path("release-notes.md").write_text(section, encoding="utf-8")


if __name__ == "__main__":
    main()
