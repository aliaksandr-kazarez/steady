import re
import shutil
import tempfile
import unittest
from pathlib import Path

from check_ios_release import IOS, check


class CheckIosReleaseTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.ios = self.tmp / "ios"
        for rel in ["Runner/Info.plist", "Runner/PrivacyInfo.xcprivacy", "Runner/Runner.entitlements",
                    "Runner.xcodeproj/project.pbxproj", "SteadyWidgets/Info.plist",
                    "SteadyWidgets/SteadyWidgets.entitlements"]:
            (self.ios / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(IOS / rel, self.ios / rel)

        shutil.copy(IOS.parent / "pubspec.yaml", self.tmp / "pubspec.yaml")

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def test_repo_settings_pass(self):
        self.assertEqual(check(self.ios), [])

    def test_missing_purpose_string_fails(self):
        plist = self.ios / "Runner/Info.plist"
        plist.write_text(plist.read_text().replace("NSHealthUpdateUsageDescription", "XNotAKey"))
        self.assertTrue(any("NSHealthUpdateUsageDescription" in e for e in check(self.ios)))

    def test_missing_privacy_manifest_fails(self):
        (self.ios / "Runner/PrivacyInfo.xcprivacy").unlink()
        self.assertTrue(any("PrivacyInfo.xcprivacy is missing" in e for e in check(self.ios)))

    def test_manifest_not_in_resources_fails(self):
        pbx = self.ios / "Runner.xcodeproj/project.pbxproj"
        pbx.write_text(pbx.read_text().replace("PrivacyInfo.xcprivacy in Resources", "x"))
        self.assertTrue(any("not in the Runner resources" in e for e in check(self.ios)))

    def test_missing_shared_keychain_group_fails(self):
        ent = self.ios / "SteadyWidgets/SteadyWidgets.entitlements"
        ent.write_text(ent.read_text().replace("steady.shared", "steady.other"))
        self.assertTrue(any("SteadyWidgets.entitlements: keychain group" in e for e in check(self.ios)))

    def test_app_keychain_group_must_stay_first(self):
        ent = self.ios / "Runner/Runner.entitlements"
        text = ent.read_text()
        own = "<string>$(AppIdentifierPrefix)io.github.aliaksandrkazarez.steady</string>"
        shared = "<string>$(AppIdentifierPrefix)io.github.aliaksandrkazarez.steady.shared</string>"
        ent.write_text(text.replace(own, "@@").replace(shared, own).replace("@@", shared))
        self.assertTrue(any("must stay first" in e for e in check(self.ios)))

    def test_widget_version_must_follow_the_app(self):
        plist = self.ios / "SteadyWidgets/Info.plist"
        plist.write_text(plist.read_text().replace("$(FLUTTER_BUILD_NUMBER)", "1"))
        self.assertTrue(any("SteadyWidgets/Info.plist: CFBundleVersion" in e for e in check(self.ios)))

    def test_widget_not_embedded_fails(self):
        pbx = self.ios / "Runner.xcodeproj/project.pbxproj"
        pbx.write_text(pbx.read_text().replace("SteadyWidgets.appex in Embed Foundation Extensions", "x"))
        self.assertTrue(any("not embedded" in e for e in check(self.ios)))

    def test_non_calver_version_fails(self):
        pubspec = self.tmp / "pubspec.yaml"
        pubspec.write_text(re.sub(r"^version:.*$", "version: 0.1.0+1", pubspec.read_text(), flags=re.M))
        self.assertTrue(any("CalVer" in e for e in check(self.ios)))

    def test_leading_zero_month_fails(self):
        pubspec = self.tmp / "pubspec.yaml"
        pubspec.write_text(re.sub(r"^version:.*$", "version: 26.01.1+1", pubspec.read_text(), flags=re.M))
        self.assertTrue(any("CalVer" in e for e in check(self.ios)))


if __name__ == "__main__":
    unittest.main()
