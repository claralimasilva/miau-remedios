"""Verify logical reminder resources and their exact PCM payload in an APK."""
import hashlib
import io
import os
import re
import shutil
import subprocess
import sys
import tempfile
import wave
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NAMES = ("miau_alerta", "miau_alarme", "miau_alarme_com_miau")
PACKAGE = "com.example.remedios_da_clara"


def _aapt2():
    # Android SDK already provided by the existing Android build workflow.
    sdk = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT")
    tools = []
    if sdk:
        for tool in (Path(sdk) / "build-tools").glob("*/aapt2"):
            version = tool.parent.name
            if re.fullmatch(r"\d+\.\d+\.\d+", version) and tool.is_file():
                tools.append(tool)
    if tools:
        return str(max(tools, key=lambda p: tuple(map(int, p.parent.name.split(".")))))
    executable = shutil.which("aapt2")
    if executable:
        return executable
    raise RuntimeError("Android SDK aapt2 is required to verify logical resources")


def resource_paths(dump):
    """Resolve default file values of the three exact application resources.

    AAPT2 may shorten physical ZIP paths in release APKs. The logical raw/name
    in the resource table is what Android's getIdentifier uses at runtime.
    Reject missing, duplicate, non-file, alias and alternate configurations.
    """
    result = {}
    active_package = None
    current = None
    for line in dump.splitlines():
        line = line.strip()
        if line.startswith("Package name="):
            active_package = line.split()[1].removeprefix("name=")
            current = None
        elif line.startswith("type "):
            current = None
        elif line.startswith("resource "):
            current = None
            match = re.fullmatch(r"resource 0x[0-9a-fA-F]{8} raw/(\w+)(?: .*)?", line)
            if active_package == PACKAGE and match and match[1] in NAMES:
                current = match[1]
                if current in result:
                    raise ValueError(f"Duplicate logical raw resource: {current}")
                result[current] = []
        elif current and line.startswith("("):
            match = re.fullmatch(r"\(\) \(file\) (res/[A-Za-z0-9_./-]+)(?: type=\S+)?", line)
            if not match or ".." in match[1].split("/"):
                raise ValueError(f"Unexpected resource table value for {current}: {line}")
            result[current].append(match[1])
    for name in NAMES:
        if len(result.get(name, [])) != 1:
            raise ValueError(f"Expected one default file resource for {name}: {result.get(name)}")
    paths = {name: result[name][0] for name in NAMES}
    if len(set(paths.values())) != len(NAMES):
        raise ValueError("Distinct sounds refer to the same APK entry")
    return paths


def expected_payloads():
    sources = ROOT / "android-res/raw"
    payloads = {name: (sources / f"{name}.wav").read_bytes() for name in NAMES[:2]}
    with tempfile.TemporaryDirectory() as directory:
        combined = Path(directory) / "combined.wav"
        subprocess.run([sys.executable, str(ROOT / "scripts/combinar_alarmes.py"),
                        str(sources), str(combined)], check=True)
        payloads[NAMES[2]] = combined.read_bytes()
    return payloads


def verify_archive(apk, dump, expected):
    paths = resource_paths(dump)
    with zipfile.ZipFile(apk) as archive:
        entries = archive.namelist()
        for name, path in paths.items():
            if entries.count(path) != 1:
                raise ValueError(f"Expected one packaged WAV for {name} at {path}")
            payload = archive.read(path)
            with wave.open(io.BytesIO(payload), "rb") as audio:
                if audio.getnframes() <= 0 or audio.getsampwidth() != 2:
                    raise ValueError(f"Invalid or empty audio resource: {name}")
                if len(audio.readframes(audio.getnframes())) != (
                    audio.getnframes() * audio.getnchannels() * audio.getsampwidth()
                ):
                    raise ValueError(f"Truncated audio resource: {name}")
            if hashlib.sha256(payload).digest() != hashlib.sha256(expected[name]).digest():
                raise ValueError(f"Unexpected audio digest: {name}")
        return paths


def verify(apk):
    dump = subprocess.run([_aapt2(), "dump", "resources", str(apk)],
                          check=True, capture_output=True, text=True).stdout
    paths = verify_archive(apk, dump, expected_payloads())
    keep = ROOT / "android/app/src/main/res/raw/keep.xml"
    values = ET.parse(keep).getroot().attrib[
        "{http://schemas.android.com/tools}keep"
    ].split(",")
    for name in NAMES:
        if f"@raw/{name}" not in values:
            raise ValueError(f"Missing shrinker keep entry for {name}")
        print(f"Verified raw/{name} -> {paths[name]}")


if __name__ == "__main__":
    verify(Path(sys.argv[1]))
    print("Three logical WAV resources, exact payloads and keep.xml verified.")
