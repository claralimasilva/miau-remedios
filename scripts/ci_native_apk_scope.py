"""Decide when the quality workflow still needs a debug APK."""
import os
import re
import subprocess

NATIVE_PREFIXES = (
    "android/", "android-res/", "assets/", "scripts/",
    ".github/gradle/", ".github/workflows/", "pubspec.",
)


def git(*args):
    return subprocess.run(
        ["git", *args], check=True, stdout=subprocess.PIPE,
        stderr=subprocess.PIPE, encoding="utf-8", errors="surrogateescape",
    ).stdout


def valid_sha(value):
    return bool(re.fullmatch(r"[0-9a-fA-F]{40}", value))


def needs_native(event, base_sha, head_sha, manual, run_git=git):
    if event == "workflow_dispatch":
        return manual != "false"
    if not valid_sha(head_sha):
        return True
    try:
        if event == "push":
            # Match automatic-android-release.yml exactly. An untagged main
            # commit always gets a new version; an already tagged commit skips
            # release, so keep the debug validation in that case. Failure to
            # check tags must never skip the APK validation.
            run_git("fetch", "--force", "--tags")
            return bool(run_git("tag", "--points-at", head_sha, "--list", "v[0-9]*").strip())
        if event == "pull_request":
            if not valid_sha(base_sha):
                return True
            try:
                run_git("cat-file", "-e", f"{base_sha}^{{commit}}")
            except subprocess.CalledProcessError:
                run_git("fetch", "--no-tags", "--depth=1", "origin", base_sha)
            # --no-renames counts both sides of a move out of a native path.
            paths = run_git("diff", "--name-only", "-z", "--no-renames",
                            base_sha, head_sha, "--").split("\0")
            return any(path.startswith(NATIVE_PREFIXES) for path in paths)
    except (OSError, subprocess.CalledProcessError):
        return True
    return True


if __name__ == "__main__":
    build = needs_native(
        os.environ["GITHUB_EVENT_NAME"],
        os.environ.get("BASE_SHA", ""),
        os.environ.get("HEAD_SHA", ""),
        os.environ.get("MANUAL_NATIVE_BUILD", ""),
    )
    print(f"build={str(build).lower()}")
