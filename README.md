# Halo Dialer

> **Download the app:** [Halo Dialer v1.0.0 — ARM64 APK (30.6 MB)](https://github.com/Rrayan0001/Call_Dialer/releases/download/v1.0.0/app-arm64-v8a-release.apk)
>
> Android 10+ (API 29) · ARM64 phones (OnePlus 13 and most modern devices) ·
> Install the APK, open Halo, and set it as your default phone app.

**Every call has a personality.**

An Apple-inspired Android phone dialer with a Contact Poster Studio: a fast,
offline-first replacement for the default SIM dialer where every contact can
have a full-screen poster — their name behind their head, blended into the
photo, or in front of it.

Built with Flutter + Dart UI and a native Kotlin Telecom layer. Real calls go
through Android Telecom (`InCallService`, `TelecomManager.placeCall`) — no
simulated call states, no root, no Shizuku, no hidden APIs.

## Features

- **Real default-dialer calling** (P0): incoming/outgoing cellular calls,
  native lock-screen incoming UI with a full-screen poster, ongoing-call UI,
  `Notification.CallStyle` actions, mute, confirmed audio routes
  (earpiece/speaker/wired/Bluetooth), in-call DTMF, dual-SIM selection,
  emergency-call handoff left to the system.
- **Premium app** (P1): Unified and Classic layouts (switchable from the
  Calls menu), Keypad with T9, Recents (reads the OS call history), Contacts,
  Favorites with speed dial, voicemail view, just-in-time permissions, and
  onboarding that asks for the dialer role through the system dialog.
- **Monochrome Liquid Glass design**: black/ash/off-white palette, real
  backdrop-blur glass panels with specular highlights, light/dark/system/
  AMOLED themes, and reduced-motion support. Ear-proximity screening blanks
  the screen during dialing/connecting/active/held calls on the earpiece.
- **Contact Photo & Poster** (signature): iOS-style flow from the contact
  card — Avatar/Poster chooser, **Move and Scale** crop with pinch/drag and
  crop suggestions, then a full-screen styling screen with poster-name
  font & color controls, photo filters (Natural → grain), depth modes
  (text behind/in-front/mixed with the subject), **12 genuine canvas blend
  modes**, on-device ML Kit Selfie Segmentation plus manual erase/restore
  brushes, layout presets, call-screen previews, and a cached pre-rendered
  poster the native call UI loads instantly. Monogram and sticker avatars
  work without a photo.
- **Utilities**: local spam blocklist (+ `CallScreeningService` if you grant
  the screening role), per-contact notes, preferred SIM, system ringtone
  picker, SAF backup/restore, redacted diagnostics.
- **Recording library (honest)**: live two-way cellular recording is *not*
  available to a third-party dialer on stock ColorOS (see
  [`docs/recording-capability.md`](docs/recording-capability.md)). Halo ships
  an encrypted import/playback library for recordings exported from ODialer —
  and never pretends to record.

## Build & run

Tested toolchain (see `docs/device-compatibility.md`): Flutter 3.47.9 stable,
Dart 3.13.7, Android SDK 36.1, JDK 25 (Android Studio JBR).

```bash
# Point Flutter at the Android Studio JDK if your system java is missing:
flutter config --jdk-dir="/Applications/Android Studio.app/Contents/jbr/Contents/Home"

flutter pub get
flutter analyze
flutter test
flutter build apk --debug
# build/app/outputs/flutter-apk/app-debug.apk

# Install on a connected phone (adb ships with the Android SDK):
adb install -r build/app/outputs/flutter-apk/app-debug.apk
flutter build apk --release   # uses the debug signing config until you add your own keystore

# Optimized release APK for ARM64 phones (same artifact attached to GitHub Releases):
flutter build apk --release --target-platform android-arm64 --split-per-abi
# build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

Minimum Android API 29 (Android 10). App ID: `com.halodialer.app`.

## First-run setup

1. Install the APK.
2. Open Halo — onboarding explains the default-phone-app role.
3. Tap **Use Halo as phone app** and confirm in the system dialog.
4. Grant permissions just-in-time (contacts/call history are optional for
   calling; numbers still show without them).
5. Dial a test number with a consenting participant, or call your Halo number
   from another phone to see the incoming poster screen.

To switch back to ODialer (or any dialer): Android **Settings → Apps →
Default apps → Phone app**. Only one app holds the phone role at a time.

## Screenshots

| Interface | Contact photo flow |
|---|---|
| ![Halo interface](docs/halo-ui-preview.png) | ![Contact photo flow](docs/halo-contact-photo-preview.png) |

## Contact Photo & Poster

Contacts → contact → **Contact Photo & Poster** (or Recents → entry →
Edit poster). Choose **Avatar** or **Poster**, pick a photo (or a monogram/
sticker), position it in **Move and Scale**, then style the name's font,
color and size, pick a filter, and tap **Done**. The saved poster is set
active for that contact and appears on incoming, outgoing, and active calls.
Posters are local to this phone — they don't change what other people see.

## Troubleshooting (ColorOS / OnePlus)

- **Incoming screen doesn't appear full-screen:** ColorOS may restrict
  background activity launches. Halo falls back to the high-importance call
  notification (tap Answer there). Also check Settings → Apps → Halo Dialer →
  Battery: allow unrestricted background activity, and Notifications →
  allow full-screen/call notifications.
- **Role request does nothing:** some firmware builds only offer the role
  from Settings → Apps → Default apps → Phone app. Halo links you there via
  onboarding/settings if the system dialog is unavailable.
- **Recording:** if ODialer's recording matters most, switch the default
  phone app back to ODialer; Halo can still import its exported recordings.
- **Screen stays on near your ear:** proximity screening only engages on the
  earpiece route. If the call is on speaker/Bluetooth/headset, the screen
  correctly stays on — switch the audio route back to the earpiece.

## Docs

- [`docs/architecture.md`](docs/architecture.md) — layers, decisions, bridge contract
- [`docs/device-compatibility.md`](docs/device-compatibility.md) — verified toolchain + OnePlus 13 test checklist
- [`docs/recording-capability.md`](docs/recording-capability.md) — recording investigation & honest fallback
- [`docs/testing.md`](docs/testing.md) — test results and the §11 matrix status
- [`docs/privacy.md`](docs/privacy.md) — data inventory & permissions

Spec: [`Halo_Dialer_Mega_Development_Prompt.md`](Halo_Dialer_Mega_Development_Prompt.md)

## Privacy in one paragraph

No `INTERNET` permission, no account, no ads/analytics SDKs. Contacts/call
history are read through system providers only when you grant permission.
Posters, notes and imported recordings live in app-private storage;
recordings are encrypted with an Android Keystore key. Diagnostics are
redacted (no numbers/names). Backups are user-initiated zip files you place
yourself via the storage picker.
