#!/usr/bin/env python3
"""Build-time feature flags: which features a build includes.

Reads app/feature_flags.json. A build has a profile, "test" (TestFlight)
or "store" (App Review). For a flag that a profile leaves out, its Dart
code is cut by a --dart-define and its iOS setup (Info.plist keys,
UIBackgroundModes entries, entitlement keys) is removed before building,
so the build never declares a feature it does not have.

  build_flags.py defines --profile P        the --dart-define arguments, one per line
  build_flags.py strip   --profile P        remove left-out iOS setup from app/ios (prints JSON)
  build_flags.py verify  --profile P APP    fail if a built Runner.app still declares any of it

Run from the repo root, or pass --root.
"""

import argparse
import glob
import json
import os
import plistlib
import sys

PROFILES = ("test", "store")


def load(root):
    with open(os.path.join(root, "app", "feature_flags.json")) as f:
        manifest = json.load(f)
    flags = manifest["flags"]
    for key, flag in flags.items():
        for p in PROFILES:
            if not isinstance(flag["built"].get(p), bool):
                raise ValueError("flag %s: built.%s must be true or false" % (key, p))
        if not flag["define"].startswith("STEADY_FLAG_"):
            raise ValueError("flag %s: define must start with STEADY_FLAG_" % key)
    return flags


def left_out(flags, profile):
    return {k: f for k, f in flags.items() if not f["built"][profile]}


def defines(flags, profile):
    out = ["--dart-define=STEADY_PROFILE=%s" % profile]
    for key in sorted(flags):
        f = flags[key]
        out.append("--dart-define=%s=%s" % (f["define"], "true" if f["built"][profile] else "false"))
    return out


def removals(flags, profile):
    """What a build of [profile] must not declare."""
    info, modes, ents = set(), set(), set()
    for f in left_out(flags, profile).values():
        ios = f.get("ios", {})
        info.update(ios.get("infoPlist", []))
        modes.update(ios.get("backgroundModes", []))
        ents.update(ios.get("entitlements", []))
    return {"infoPlist": sorted(info), "backgroundModes": sorted(modes), "entitlements": sorted(ents)}


def _strip_plist(path, keys, modes=()):
    with open(path, "rb") as f:
        data = plistlib.load(f)
    removed = [k for k in keys if k in data]
    for k in removed:
        del data[k]
    bg = data.get("UIBackgroundModes")
    if isinstance(bg, list):
        gone = [m for m in bg if m in modes]
        if gone:
            removed += ["UIBackgroundModes:" + m for m in gone]
            kept = [m for m in bg if m not in modes]
            if kept:
                data["UIBackgroundModes"] = kept
            else:
                del data["UIBackgroundModes"]
    if removed:
        with open(path, "wb") as f:
            plistlib.dump(data, f)
    return removed


def strip(root, flags, profile):
    want = removals(flags, profile)
    ios = os.path.join(root, "app", "ios")
    done = {}
    plists = [os.path.join(ios, "Runner", "Info.plist")]
    for p in plists:
        if os.path.exists(p):
            r = _strip_plist(p, want["infoPlist"], want["backgroundModes"])
            if r:
                done[os.path.relpath(p, root)] = r
    for p in sorted(glob.glob(os.path.join(ios, "*", "*.entitlements"))):
        r = _strip_plist(p, want["entitlements"])
        if r:
            done[os.path.relpath(p, root)] = r
    return {"profile": profile, "leftOut": sorted(left_out(flags, profile)), "stripped": want, "changed": done}


def verify(flags, profile, app):
    """Problems with a built Runner.app (empty when it is clean)."""
    want = removals(flags, profile)
    with open(os.path.join(app, "Info.plist"), "rb") as f:
        info = plistlib.load(f)
    problems = ["Info.plist still has %s" % k for k in want["infoPlist"] if k in info]
    modes = info.get("UIBackgroundModes") or []
    problems += ["UIBackgroundModes still has %s" % m for m in want["backgroundModes"] if m in modes]
    return problems


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("command", choices=["defines", "strip", "verify"])
    ap.add_argument("--profile", required=True, choices=PROFILES)
    ap.add_argument("--root", default=".")
    ap.add_argument("app", nargs="?")
    args = ap.parse_args(argv)
    flags = load(args.root)
    if args.command == "defines":
        print("\n".join(defines(flags, args.profile)))
    elif args.command == "strip":
        print(json.dumps(strip(args.root, flags, args.profile), indent=2, sort_keys=True))
    else:
        if not args.app:
            ap.error("verify needs the path of the built Runner.app")
        problems = verify(flags, args.profile, args.app)
        for p in problems:
            print("::error::%s build: %s" % (args.profile, p))
        if problems:
            return 1
        print("%s build declares nothing it leaves out." % args.profile)
    return 0


if __name__ == "__main__":
    sys.exit(main())
