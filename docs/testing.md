# Testing

## What actually ran (2026-12-15, build Mac, no phone attached)

```bash
flutter analyze   # 0 errors (remaining items are info-level lints)
flutter test      # 18/18 passed
flutter build apk --debug   # built successfully (app-debug.apk)
```

Test files:

| File | Covers |
|---|---|
| `test/widget_test.dart` | App shell lands on keypad; tapping keys appends digits with caret intact; onboarding gate appears when the dialer role is not held and offers preview mode |
| `test/models_test.dart` | Bridge DTO parsing (call snapshot elapsed math, capabilities incl. recording-unavailable honesty, settings incl. speed-dial JSON, contact prefs) |
| `test/poster_compositor_test.dart` | All 12 blend modes map to distinct real `BlendMode`s; filter matrix identity/monochrome; project JSON round-trip (depth/blend/strokes preserved); PNG export dimensions/aspect; **multiply blend measurably darkens vs normal at the glyph**; depth-behind renders the masked subject above the name; manual mask paint-select then erase; T9 encode/match |

> Note: the multiply-vs-normal pixel test is the regression guard for the
> spec §4.4/§11 requirement that blend modes be genuine compositing, not
> opacity substitutes.

## What did NOT run (blocked on hardware)

- Android instrumentation tests (native activities, notifications) — no device/emulator with a SIM profile was used for cellular paths; emulator verification is not proof of Telecom/OEM behavior (spec §11).
- Every physical-device row in `docs/device-compatibility.md` (OnePlus 13 matrix).
- `integration_test/app_test.dart` (skeleton included; run on device with `flutter test integration_test`).

## Spec §11 matrix — implementation status

| Area | Code | Unit/widget tests | Device |
|---|---|---|---|
| Role accept/deny + preview mode | ✅ | ✅ gate test | ⏳ |
| Real outgoing/incoming via Telecom | ✅ | commands typed; fake-timer-free by construction | ⏳ |
| Lock screen / FSI fallback notification | ✅ | — | ⏳ |
| Process death reconciliation | ✅ (repository re-reads Telecom) | — | ⏳ |
| Hold/swap/merge gates | ✅ capability-gated | — | ⏳ |
| Audio routes/mute confirmed-only | ✅ | — | ⏳ |
| DTMF start/stop | ✅ | — | ⏳ |
| Dual SIM / eSIM / no-SIM fallbacks | ✅ | — | ⏳ |
| Permission denied → numeric fallback | ✅ | ✅ onboarding model | ⏳ |
| Unknown/duplicate contacts → no false identity | ✅ | ✅ lookup semantics in models | ⏳ |
| Poster depth/blend/transforms, undo/redo, cache-miss fallback | ✅ | ✅ compositor tests | ⏳ (visual) |
| Segmentation unavailable → manual + depth-off | ✅ | ✅ manual-stroke tests | ⏳ (model quality) |
| Recording unavailable honesty; import library | ✅ | ✅ capability parsing | ⏳ (ODialer export SAF test) |
| Backup invalid/tampered archive rejection | ✅ (traversal/size/version guards) | — | ⏳ |
| Release install/upgrade | debug-signed APK builds | — | ⏳ signing setup |

## Commands

```bash
flutter analyze
flutter test
flutter build apk --debug
flutter build apk --release     # after configuring your upload keystore
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```
