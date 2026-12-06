#!/usr/bin/env python3
"""Generate a versioned Markdown changelog from commits between two refs."""
from __future__ import annotations

import argparse
import re
import subprocess
from datetime import date
from pathlib import Path

CATEGORIES = [
    ("Novidades", re.compile(r"^(?:feat|feature)(?:\([^)]*\))?!?:\s*", re.I)),
    ("Correções", re.compile(r"^(?:fix|bugfix)(?:\([^)]*\))?!?:\s*", re.I)),
    ("Melhorias visuais", re.compile(r"^(?:style|ui|design)(?:\([^)]*\))?!?:\s*", re.I)),
    ("Desempenho", re.compile(r"^(?:perf|performance)(?:\([^)]*\))?!?:\s*", re.I)),
    ("Refatorações", re.compile(r"^(?:refactor)(?:\([^)]*\))?!?:\s*", re.I)),
    ("Documentação", re.compile(r"^(?:docs|doc)(?:\([^)]*\))?!?:\s*", re.I)),
    ("Outras melhorias", re.compile(r"^(?:chore|build|ci|test|revert)(?:\([^)]*\))?!?:\s*", re.I)),
]


def run(*args: str) -> str:
    return subprocess.check_output(args, text=True).strip()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--base-tag", required=True)
    parser.add_argument("--head-sha", required=True)
    parser.add_argument("--version", required=True)
    args = parser.parse_args()

    subjects = run(
        "git", "log", "--no-merges", "--reverse", "--format=%s",
        f"{args.base_tag}..{args.head_sha}",
    ).splitlines()

    groups: dict[str, list[str]] = {}
    for subject in subjects:
        message = subject.strip()
        if not message:
            continue
        category = "Outras melhorias"
        clean = message
        for name, pattern in CATEGORIES:
            match = pattern.match(message)
            if match:
                category = name
                clean = message[match.end():].strip()
                break
        clean = clean[:1].upper() + clean[1:] if clean else message
        groups.setdefault(category, []).append(clean)

    if not groups:
        groups["Outras melhorias"] = ["Ajustes internos e manutenção do aplicativo."]

    compare_url = (
        "https://github.com/claralimasilva/miau-remedios/compare/"
        f"{args.base_tag}...{args.head_sha}"
    )
    section = [f"## [{args.version}] - {date.today().isoformat()}", ""]
    for category, _ in CATEGORIES:
        entries = groups.get(category, [])
        if entries:
            section.extend([f"### {category}", ""])
            section.extend(f"- {entry}" for entry in entries)
            section.append("")
    section.extend([f"[Comparação completa]({compare_url})", ""])
    section_text = "\n".join(section).rstrip() + "\n"

    changelog_path = Path("CHANGELOG.md")
    existing = changelog_path.read_text() if changelog_path.exists() else "# Changelog\n\n"
    version_heading = re.compile(
        rf"^## \[{re.escape(args.version)}\].*$", re.MULTILINE
    )
    if version_heading.search(existing):
        existing = version_heading.sub(section[0], existing, count=1)
        next_heading = re.search(
            r"^## \[", existing[existing.find(section[0]) + len(section[0]):],
            re.MULTILINE,
        )
        start = existing.find(section[0])
        end = (start + len(section[0]) + next_heading.start()
               if next_heading else len(existing))
        existing = existing[:start] + section_text + existing[end:].lstrip("\n")
    else:
        header = "# Changelog\n\n"
        if existing.startswith(header):
            existing = header + section_text + "\n" + existing[len(header):].lstrip("\n")
        else:
            existing = header + section_text + "\n" + existing.lstrip("\n")
    changelog_path.write_text(existing.rstrip() + "\n")
    Path("release-notes.md").write_text(section_text)


if __name__ == "__main__":
    main()
