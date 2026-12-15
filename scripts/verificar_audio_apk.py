"""Check reminder resources in a clean Android debug APK."""
import io
import sys
import wave
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NAMES = ("miau_alerta", "miau_alarme", "miau_alarme_com_miau")


def verify(apk):
    with zipfile.ZipFile(apk) as archive:
        for name in NAMES:
            candidates = [
                entry for entry in archive.namelist()
                if entry.startswith("res/raw") and entry.endswith(f"/{name}.wav")
            ]
            if len(candidates) != 1:
                raise ValueError(f"Expected one packaged WAV for {name}: {candidates}")
            with wave.open(io.BytesIO(archive.read(candidates[0])), "rb") as audio:
                if audio.getnframes() <= 0 or audio.getsampwidth() != 2:
                    raise ValueError(f"Invalid or empty audio resource: {name}")
    keep = ROOT / "android/app/src/main/res/raw/keep.xml"
    values = ET.parse(keep).getroot().attrib[
        "{http://schemas.android.com/tools}keep"
    ].split(",")
    for name in NAMES:
        if f"@raw/{name}" not in values:
            raise ValueError(f"Missing shrinker keep entry for {name}")


if __name__ == "__main__":
    verify(Path(sys.argv[1]))
    print("Three packaged WAV resources and keep.xml verified.")
