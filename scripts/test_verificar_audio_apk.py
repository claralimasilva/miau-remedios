import io
import tempfile
import unittest
import wave
import zipfile
from pathlib import Path

from verificar_audio_apk import NAMES, verify


class AudioApkTest(unittest.TestCase):
    def build_fixture(self, target, names, invalid=False):
        with zipfile.ZipFile(target, "w") as apk:
            for name in names:
                stream = io.BytesIO()
                with wave.open(stream, "wb") as audio:
                    audio.setparams((1, 2, 22050, 0, "NONE", "not compressed"))
                    if not invalid:
                        audio.writeframes(b"\x00\x01" * 100)
                apk.writestr(f"res/raw/{name}.wav", stream.getvalue())

    def test_accepts_three_wavs(self):
        with tempfile.TemporaryDirectory() as directory:
            apk = Path(directory) / "test.apk"
            self.build_fixture(apk, NAMES)
            verify(apk)

    def test_rejects_missing_or_empty_wav(self):
        with tempfile.TemporaryDirectory() as directory:
            apk = Path(directory) / "test.apk"
            self.build_fixture(apk, NAMES[:2])
            with self.assertRaises(ValueError):
                verify(apk)
            self.build_fixture(apk, NAMES, invalid=True)
            with self.assertRaises(ValueError):
                verify(apk)
