import io
import unittest
import warnings
import wave
import zipfile

from verificar_audio_apk import NAMES, PACKAGE, verify_archive


def wav(sample, empty=False):
    stream = io.BytesIO()
    with wave.open(stream, "wb") as audio:
        audio.setparams((1, 2, 22050, 0, "NONE", "not compressed"))
        if not empty:
            audio.writeframes(bytes([sample, 0]) * 100)
    return stream.getvalue()


class AudioApkTest(unittest.TestCase):
    def setUp(self):
        self.paths = {name: f"res/a{index}.wav" for index, name in enumerate(NAMES)}
        self.expected = {name: wav(index + 1) for index, name in enumerate(NAMES)}

    def dump(self):
        return f"Package name={PACKAGE} id=7f\n  type raw id=10 entryCount=3\n" + "".join(
            f"    resource 0x7f1000{index:02x} raw/{name}\n"
            f"      () (file) {self.paths[name]} type=UNKNOWN\n"
            for index, name in enumerate(NAMES)
        )

    def fixture(self, omit=None, duplicate=None, altered=None, empty=None):
        stream = io.BytesIO()
        with zipfile.ZipFile(stream, "w") as apk:
            for name, path in self.paths.items():
                if name == omit:
                    continue
                data = wav(99) if name == altered else (
                    wav(1, empty=True) if name == empty else self.expected[name])
                apk.writestr(path, data)
                if name == duplicate:
                    with warnings.catch_warnings():
                        warnings.simplefilter("ignore", UserWarning)
                        apk.writestr(path, data)
        stream.seek(0)
        return stream

    def test_accepts_renamed_and_original_paths(self):
        self.assertEqual(verify_archive(self.fixture(), self.dump(), self.expected), self.paths)
        self.paths = {name: f"res/raw/{name}.wav" for name in NAMES}
        self.assertEqual(verify_archive(self.fixture(), self.dump(), self.expected), self.paths)

    def test_rejects_missing_logical_name(self):
        dump = self.dump().replace("raw/miau_alerta\n", "raw/renamed\n")
        with self.assertRaises(ValueError):
            verify_archive(self.fixture(), dump, self.expected)

    def test_rejects_missing_or_duplicate_zip_entry(self):
        for fixture in (self.fixture(omit=NAMES[0]), self.fixture(duplicate=NAMES[0])):
            with self.assertRaises(ValueError):
                verify_archive(fixture, self.dump(), self.expected)

    def test_rejects_duplicate_logical_name_and_nondefault_value(self):
        dump = self.dump()
        for invalid in (dump + dump, dump.replace("() (file)", "(land) (file)", 1)):
            with self.assertRaises(ValueError):
                verify_archive(self.fixture(), invalid, self.expected)

    def test_rejects_empty_and_wrong_audio_digest(self):
        for fixture in (self.fixture(empty=NAMES[0]), self.fixture(altered=NAMES[0])):
            with self.assertRaises(ValueError):
                verify_archive(fixture, self.dump(), self.expected)

    def test_rejects_wrong_package_and_alias(self):
        dump = self.dump()
        for invalid in (dump.replace(PACKAGE, "other.package"),
                        dump.replace("() (file) res/a0.wav type=UNKNOWN", "() @raw/other")):
            with self.assertRaises(ValueError):
                verify_archive(self.fixture(), invalid, self.expected)

    def test_rejects_shared_resource_path(self):
        dump = self.dump().replace("res/a1.wav", "res/a0.wav")
        with self.assertRaises(ValueError):
            verify_archive(self.fixture(), dump, self.expected)
