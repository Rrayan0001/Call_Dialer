# Device & toolchain compatibility

## Verified build environment (2026-12-15, this Mac)

| Component | Version (verified) |
|---|---|
| Flutter | 3.47.9 stable |
| Dart | 3.13.7 |
| Android SDK | 36.1.0 (platforms android-33…37.0 installed) |
| Build tools | 36.1.0 |
| Android Gradle Plugin | 9.1.0 (template-pinned) |
| Kotlin | 2.4.0 (template-pinned) |
| JDK | OpenJDK 25.0.4 via Android Studio JBR (`flutter config --jdk-dir=...`) |
| compileSdk / targetSdk | Flutter defaults (36-class); minSdk raised to **29** (spec §1.3) |
| androidx.core:core-ktx | 1.18.0 (1.19.1 needs compileSdk 37 — beyond AGP 9.1's max) |
| androidx.appcompat | 1.7.1 |
| ML Kit Selfie Segmentation | `com.google.mlkit:segmentation-selfie:16.0.0-beta6` (bundled model, offline) |
| Flutter deps | resolved by pub (see `pubspec.lock`): flutter_riverpod 3.5.x, image_picker, path_provider, path |

Build verified: `flutter build apk --debug` → `app-debug.apk` (~211 MB debug
universal APK incl. ML Kit model + all ABIs). Release split-per-ABI:
`app-arm64-v8a-release.apk` ≈ 31 MB (install this on the OnePlus 13),
armeabi-v7a ≈ 25 MB, x86_64 ≈ 34 MB; universal release ≈ 80 MB.
`flutter analyze`: 0 errors. `flutter test`: 18/18 pass.
Library-merged `INTERNET`/`ACCESS_NETWORK_STATE` permissions are stripped in
the app manifest (`tools:node="remove"`, verified via `aapt2 dump badging`).

## Target device: OnePlus 13 (ColorOS 17) — PENDING physical verification

No device was attached to the build Mac (`adb devices` empty) at build time.
The following must be recorded on the real phone before claiming device
verification (spec §1.3/§11). Until then, every cellular/lock-screen/OEM item
below is **implemented + unit-tested, not device-verified**.

### Record first
- [ ] Model number, `adb shell getprop ro.build.version.sdk`, ColorOS build (`ro.build.display.id`), region, carrier(s)/SIM+eSIM state
- [ ] Stock dialer present (`com.oplus.dialer`), current default phone app
- [ ] `ROLE_DIALER` request flow accepted from Halo onboarding
- [ ] `NotificationManager.canUseFullScreenIntent()` result for Halo
- [ ] Battery/background restrictions applied to Halo by ColorOS

### Call matrix (consenting participants only; never live emergency numbers)
- [ ] Outgoing from keypad/contacts/recents/favorites/`ACTION_DIAL` intent — correct number, chosen SIM, no duplicate call, no auto-dial from intent
- [ ] Incoming unlocked / locked / screen-off — poster UI within ~500 ms warm, controls work, resources released on hangup
- [ ] App backgrounded/killed mid-call — state reconciled from Telecom, no stuck UI or orphan notifications
- [ ] Hold/swap/merge/conference with call waiting — gates match real capabilities on both SIMs
- [ ] Earpiece/speaker/wired/Bluetooth + mute — confirmed route only (API 34+ CallEndpoint on ColorOS's actual API level; legacy fallback otherwise)
- [ ] In-call keypad DTMF start/stop (no stuck tone)
- [ ] Two SIMs, SIM removed/disabled, airplane mode, Wi-Fi calling states — accurate labels + actionable errors, no crashes
- [ ] Contacts permission denied/revoked mid-use — numeric identity + generic poster, calling unaffected
- [ ] Unknown/private caller + duplicate contacts — no wrong-name/wrong-poster attribution
- [ ] Large font scale, TalkBack on call screens, reduced motion

### Poster matrix
- [ ] Large/HEIC/EXIF-rotated photo imports without OOM; mask aligned under zoom/rotate
- [ ] Depth behind/in-front/mixed occlusion correctness on device photos
- [ ] Blend modes vs editor preview (multiply/screen/overlay pixel spot-checks)
- [ ] Cache deleted/corrupted → instant initials fallback, controls work
- [ ] Incoming call with no Flutter engine warm — native poster loads from cache file

## Known OEM risks

- **ColorOS background-launch limits** may refuse the direct
  `IncomingCallActivity` launch from `InCallService`; the full-screen-intent
  notification is the documented fallback path and is always posted.
- **Battery optimization** may kill the process between calls; Telecom
  re-bind (`onCallAdded` for existing calls) reconciles state on return.
- **FSI eligibility** varies by Android version/role; onboarding + settings
  surface the real `canUseFullScreenIntent` value instead of assuming it.
- **Play distribution** would additionally need Call Log / FSI policy
  declarations; initial distribution is sideload APK.
