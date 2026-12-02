"""Checks the iOS settings TestFlight and App Store processing rely on.

A missing purpose string or privacy manifest only fails after upload, in an
email from Apple, so this catches it in CI instead. Usage:
    python3 tools/ios_release/check_ios_release.py
"""

import plistlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
IOS = ROOT / "app" / "ios"
BUNDLE_ID = "io.github.aliaksandrkazarez.steady"
WIDGET_BUNDLE_ID = f"{BUNDLE_ID}.widgets"
SHARED_GROUP = "$(AppIdentifierPrefix)io.github.aliaksandrkazarez.steady.shared"

# Purpose strings Apple requires because a linked framework references the API.
REQUIRED_STRINGS = ["NSHealthShareUsageDescription", "NSHealthUpdateUsageDescription"]


def check(ios_dir: Path = IOS) -> list[str]:
    errors = []
    info = plistlib.loads((ios_dir / "Runner" / "Info.plist").read_bytes())
    for key in REQUIRED_STRINGS:
        if not str(info.get(key, "")).strip():
            errors.append(f"Info.plist: {key} is missing or empty")
    if info.get("ITSAppUsesNonExemptEncryption") is not False:
        errors.append("Info.plist: ITSAppUsesNonExemptEncryption must be false (HTTPS only, exempt)")
    if info.get("CFBundleVersion") != "$(FLUTTER_BUILD_NUMBER)":
        errors.append("Info.plist: CFBundleVersion must come from the build number")

    manifest_path = ios_dir / "Runner" / "PrivacyInfo.xcprivacy"
    if not manifest_path.exists():
        errors.append("Runner/PrivacyInfo.xcprivacy is missing")
    else:
        manifest = plistlib.loads(manifest_path.read_bytes())
        if manifest.get("NSPrivacyTracking") is not False:
            errors.append("PrivacyInfo.xcprivacy: NSPrivacyTracking must be false")
        if manifest.get("NSPrivacyCollectedDataTypes") != []:
            errors.append("PrivacyInfo.xcprivacy: the app collects no data; keep the list empty")

    entitlements = plistlib.loads((ios_dir / "Runner" / "Runner.entitlements").read_bytes())
    if entitlements.get("com.apple.developer.healthkit") is not True:
        errors.append("Runner.entitlements: HealthKit entitlement is missing")

    # Widgets: the app and the extension share the snapshot in one keychain
    # group, and App Store Connect rejects an extension whose version differs.
    groups = entitlements.get("keychain-access-groups", [])
    if SHARED_GROUP not in groups:
        errors.append(f"Runner.entitlements: keychain group {SHARED_GROUP} is missing")
    elif groups[0] != "$(AppIdentifierPrefix)" + BUNDLE_ID:
        errors.append("Runner.entitlements: the app's own keychain group must stay first (the default for saved secrets)")
    widget_dir = ios_dir / "SteadyWidgets"
    if widget_dir.exists():
        widget_ent = plistlib.loads((widget_dir / "SteadyWidgets.entitlements").read_bytes())
        if SHARED_GROUP not in widget_ent.get("keychain-access-groups", []):
            errors.append(f"SteadyWidgets.entitlements: keychain group {SHARED_GROUP} is missing")
        widget_info = plistlib.loads((widget_dir / "Info.plist").read_bytes())
        if widget_info.get("CFBundleVersion") != "$(FLUTTER_BUILD_NUMBER)":
            errors.append("SteadyWidgets/Info.plist: CFBundleVersion must come from the build number")
        if widget_info.get("CFBundleShortVersionString") != "$(FLUTTER_BUILD_NAME)":
            errors.append("SteadyWidgets/Info.plist: CFBundleShortVersionString must come from the build name")
        point = widget_info.get("NSExtension", {}).get("NSExtensionPointIdentifier")
        if point != "com.apple.widgetkit-extension":
            errors.append("SteadyWidgets/Info.plist: not a WidgetKit extension")

    project = (ios_dir / "Runner.xcodeproj" / "project.pbxproj").read_text()
    if widget_dir.exists():
        if f"PRODUCT_BUNDLE_IDENTIFIER = {WIDGET_BUNDLE_ID};" not in project:
            errors.append(f"project.pbxproj: widget bundle ID is not {WIDGET_BUNDLE_ID}")
        if "SteadyWidgets.appex in Embed Foundation Extensions" not in project:
            errors.append("project.pbxproj: SteadyWidgets.appex is not embedded in Runner")
    if "PrivacyInfo.xcprivacy in Resources" not in project:
        errors.append("project.pbxproj: PrivacyInfo.xcprivacy is not in the Runner resources")
    if f"PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};" not in project:
        errors.append(f"project.pbxproj: bundle ID is not {BUNDLE_ID}")
    pubspec = ios_dir.parent / "pubspec.yaml"
    if pubspec.exists():
        match = re.search(r"^version:\s*(\S+)", pubspec.read_text(), re.M)
        version = match.group(1).split("+")[0] if match else ""
        if not re.fullmatch(r"[1-9]\d*\.[1-9]\d*\.(0|[1-9]\d*)", version):
            errors.append(f"pubspec.yaml: version '{version}' is not CalVer YY.M.N without leading zeros (README, CI/CD)")
    return errors


if __name__ == "__main__":
    problems = check()
    for p in problems:
        print(f"error: {p}")
    if not problems:
        print("iOS release settings OK")
    sys.exit(1 if problems else 0)
