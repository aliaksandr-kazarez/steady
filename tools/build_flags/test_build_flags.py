import json
import os
import plistlib
import tempfile
import unittest

import build_flags as bf

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))

MANIFEST = {
    "flags": {
        "radio": {
            "define": "STEADY_FLAG_RADIO",
            "built": {"test": True, "store": False},
            "ios": {
                "infoPlist": ["NSRadioUsageDescription"],
                "backgroundModes": ["radio-central"],
                "entitlements": ["com.example.radio"],
            },
        },
        "plain": {"define": "STEADY_FLAG_PLAIN", "built": {"test": True, "store": True}},
    }
}


class Fixture(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name
        os.makedirs(os.path.join(self.root, "app", "ios", "Runner"))
        os.makedirs(os.path.join(self.root, "app", "ios", "Widgets"))
        with open(os.path.join(self.root, "app", "feature_flags.json"), "w") as f:
            json.dump(MANIFEST, f)
        self.info = os.path.join(self.root, "app", "ios", "Runner", "Info.plist")
        self.write(self.info, {
            "CFBundleName": "Steady",
            "NSRadioUsageDescription": "Finds radios.",
            "UIBackgroundModes": ["fetch", "radio-central"],
        })
        self.ents = os.path.join(self.root, "app", "ios", "Runner", "Runner.entitlements")
        self.write(self.ents, {"com.apple.developer.healthkit": True, "com.example.radio": True})
        self.widget = os.path.join(self.root, "app", "ios", "Widgets", "Widgets.entitlements")
        self.write(self.widget, {"keychain-access-groups": ["x"]})

    def tearDown(self):
        self.tmp.cleanup()

    def write(self, path, data):
        with open(path, "wb") as f:
            plistlib.dump(data, f)

    def read(self, path):
        with open(path, "rb") as f:
            return plistlib.load(f)

    def flags(self):
        return bf.load(self.root)


class DefinesTest(Fixture):
    def test_profile_and_built_flags(self):
        self.assertEqual(bf.defines(self.flags(), "store"), [
            "--dart-define=STEADY_PROFILE=store",
            "--dart-define=STEADY_FLAG_PLAIN=true",
            "--dart-define=STEADY_FLAG_RADIO=false",
        ])
        self.assertIn("--dart-define=STEADY_FLAG_RADIO=true", bf.defines(self.flags(), "test"))


class StripTest(Fixture):
    def test_store_build_loses_the_left_out_setup(self):
        report = bf.strip(self.root, self.flags(), "store")
        self.assertEqual(report["leftOut"], ["radio"])
        info = self.read(self.info)
        self.assertNotIn("NSRadioUsageDescription", info)
        self.assertEqual(info["UIBackgroundModes"], ["fetch"])
        self.assertEqual(info["CFBundleName"], "Steady")
        self.assertEqual(self.read(self.ents), {"com.apple.developer.healthkit": True})
        self.assertEqual(self.read(self.widget), {"keychain-access-groups": ["x"]})
        self.assertEqual(sorted(report["changed"]), [
            "app/ios/Runner/Info.plist", "app/ios/Runner/Runner.entitlements"])

    def test_last_background_mode_removes_the_key(self):
        self.write(self.info, {"UIBackgroundModes": ["radio-central"]})
        bf.strip(self.root, self.flags(), "store")
        self.assertNotIn("UIBackgroundModes", self.read(self.info))

    def test_test_build_keeps_everything(self):
        before = open(self.info, "rb").read()
        report = bf.strip(self.root, self.flags(), "test")
        self.assertEqual(report["changed"], {})
        self.assertEqual(open(self.info, "rb").read(), before)


class VerifyTest(Fixture):
    def app(self, info):
        app = os.path.join(self.root, "Runner.app")
        os.makedirs(app, exist_ok=True)
        self.write(os.path.join(app, "Info.plist"), info)
        return app

    def test_flags_what_is_left(self):
        app = self.app({"NSRadioUsageDescription": "x", "UIBackgroundModes": ["radio-central"]})
        self.assertEqual(len(bf.verify(self.flags(), "store", app)), 2)
        self.assertEqual(bf.verify(self.flags(), "test", app), [])

    def test_clean_build_passes(self):
        app = self.app({"UIBackgroundModes": ["fetch"]})
        self.assertEqual(bf.verify(self.flags(), "store", app), [])


class ManifestTest(unittest.TestCase):
    def test_the_real_manifest_loads(self):
        flags = bf.load(REPO)
        self.assertIn("librelinkup", flags)

    def test_bad_manifest_is_refused(self):
        with tempfile.TemporaryDirectory() as root:
            os.makedirs(os.path.join(root, "app"))
            with open(os.path.join(root, "app", "feature_flags.json"), "w") as f:
                json.dump({"flags": {"x": {"define": "X", "built": {"test": True, "store": True}}}}, f)
            with self.assertRaises(ValueError):
                bf.load(root)


if __name__ == "__main__":
    unittest.main()
