# Contributing

Steady is a lifestyle data viewer, not a medical device. It reads glucose
that a sensor's own app shares, through Apple Health / Health Connect or
LibreLinkUp, shows it next to the day, and can save it to Apple Health /
Health Connect when the person turns that on. It never connects to a
sensor, never alerts, and gives no diagnosis, dosing or food advice, in
code, copy or content. Copy describes people by what they use ("people who
wear a CGM") and never names a condition; `wording_test.dart` and `content/tool/validate_snacks.py`
enforce this.

## Code rules

- Flutter 3.50.1, Dart 3.14, one pub workspace: run `flutter pub get` at the root only.
- Before pushing, run `scripts/check.sh` (format, analyze, import boundaries, all tests). It must pass.
- The open-source page lists only the packages built into the app, from `app/lib/app/shipped_packages.g.dart`. After adding or removing a package import, run `dart run shipped_packages` (check.sh fails until you do).
- Respect the boundaries in README.md; `dart run import_lint` enforces them. Wiring of sources and data happens only in `app/lib/app/`.
- Never call `DateTime.now()` in logic: take a `Clock` (see `steady_core`).
- Times on screen are local. Tests must pass in any time zone (CI also runs them with `TZ=Asia/Kolkata`): give screen-facing test times as local `DateTime(...)`, not `DateTime.utc(...)`.
- Use `package:cupertino_ui` (not the deprecated `package:flutter/cupertino.dart`).
- Every feature ships with: unit tests for its logic, widget tests with fakes, a golden for each new screen state, and a flow in `app/integration_test/flows/` that is run both headless (`app/test/e2e/`) and on device (`app/integration_test/`).
- Regenerate goldens on Linux: `cd app && flutter test --update-goldens --tags golden`.
- No secrets, signing material, personal data or internal notes in this repo.

## Pull requests

Issues and pull requests are welcome. Changes land on `main` through an
automated publishing step rather than the merge button: an accepted pull
request is applied by the maintainer, lands on `main` as one commit, and
the pull request is then closed with a link to it.
