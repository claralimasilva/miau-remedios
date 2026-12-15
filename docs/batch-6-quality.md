# Batch 6 — Quality and performance validation

## Scope

- Report generation is separated from the home screen. CSV/PDF builders accept explicit inputs; sharing remains in the UI.
- Flutter quality checks retain formatting, analysis, all unit/widget tests, Python release tests and native APK/audio checks for applicable changes.
- The automatic formatter pushes a commit using the existing configured token. Its old SHA intentionally fails after a successful formatting push; the new SHA must pass all gates. A red superseded run is not evidence of a failing Flutter test. Never approve a merge based on a prior SHA.
- Automatic and manual signed-release workflows cache Gradle dependencies. The release trigger and signing procedure are unchanged.

## Remaining validation

- On a physical Android device: concurrent native widget and app dose registration, alarm and snooze delivery, restart, backup restoration and UI performance.
- Flutter store persistence remains multiple preference writes, not an atomic cross-process transaction.
- Measure profile-mode startup, frame times, memory and CPU with synthetic data; compare the main baseline and final batch on the same device and build mode. No performance numbers are asserted here.
