import tempfile
import unittest
from pathlib import Path
from android_version_manifest import create, published, validate, ROOT


def release(tag, **kwargs):
    name = f"miau-remedios-{tag[1:]}.apk"
    assets = [{"name": a, "state": "uploaded", "size": 10,
               "browser_download_url": ROOT + tag + "/" + a}
              for a in (name, name + ".sha256", "version.json")]
    result = dict(tag_name=tag, published_at="2026-12-15", draft=False,
                  prerelease=False, assets=assets)
    result.update(kwargs)
    return result


class ManifestTest(unittest.TestCase):
    def test_create_and_validate(self):
        with tempfile.TemporaryDirectory() as tmp:
            apk = Path(tmp) / "miau-remedios-1.0.10.apk"
            apk.write_bytes(b"abc")
            data = create("v1.0.10", apk, "Correções")
            self.assertEqual(data["sha256"], "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
            validate("v1.0.10", data, data["sha256"] + "  " + apk.name)
            with self.assertRaises(ValueError):
                validate("v1.0.10", data, "0" * 64)

    def test_select_complete_stable_numeric(self):
        self.assertEqual(published([[release("v1.0.9"), release("v1.0.10"),
                                     release("v2.0.0", draft=True),
                                     release("v3.0.0", prerelease=True),
                                     release("v4.0.0", assets=[])]]), "v1.0.10")

    def test_no_manifest(self):
        with self.assertRaises(ValueError):
            published([[release("v1.0.0", assets=[])]])
