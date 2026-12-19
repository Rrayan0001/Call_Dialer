# Recording capability investigation (spec §6)

## Question

Can Halo — a separately signed third-party default dialer — record two-sided
cellular calls on the OnePlus 13 (ColorOS 17) the way the stock ODialer
(`com.oplus.dialer`) does, including without an announcement?

## Findings

2026-12-15 review: checked Android’s [voice call + ordinary app rules](https://developer.android.com/media/platform/sharing-audio-input#voice_call_ordinary_app) and Halo’s provider and bridge. No Android device connected via `flutter devices`; firmware, OEM eligibility and exported file compatibility remain unverified. Settings → Call recordings → Choose default phone app opens Android’s default-app settings for manual selection.

1. **ODialer capability is evidence about ODialer, not about Halo.**
   ODialer is ColorOS's own dialer, signed/privileged by the OEM. Its ability
   to record (manual/automatic, per its Play listing) comes from that OEM
   position, not from anything a sideloaded APK inherits.

2. **Android reserves two-way voice-call audio capture to privileged apps.**
   Capturing the downlink/uplink voice-call streams requires protected
   permissions that ordinary apps cannot obtain; holding the *dialer role*
   (`ROLE_DIALER`) grants call control (answer/reject/place via Telecom), not
   audio capture rights. This matches Android's published guidance on sharing
   audio input (developer.android.com/media/platform/sharing-audio-input).

3. **No public, authorized OPlus recording API for custom dialers was found.**
   The investigation (official Android docs, ML Kit/Android references in the
   spec §14, and the absence of any documented OPlus third-party recording
   contract in the platform) found no supported integration point — no
   eligibility program, signing contract, or public API — that a custom
   dialer could use to capture call audio.

4. **Therefore: no live recording provider ships.**
   Per spec §0/§6.2, Halo ships `UnavailableRecordingProvider` as the default
   and only live provider. `AuthorizedOemRecordingProvider` exists as a named
   slot that currently delegates to the unavailable capabilities; it must not
   be "implemented" against hidden APIs, protected-permission tricks,
   accessibility abuse, or announcement suppression. A silent/microphone-only
   or one-sided capture is never presented as success.

## What shipped instead

- **Encrypted recording library** (`RecordingLibrary`): import audio files
  the user exported from ODialer/other apps via the Storage Access Framework,
  encrypt at rest with an Android Keystore AES-256/GCM key, list/play
  (native `MediaPlayer` on a transient decrypted cache file)/export/delete.
- **Honest UI**: the Recordings screen and in-call surfaces state plainly
  that live recording is unavailable on this device and why; settings show
  the same capability state from `getRecordingCapabilities()`.
- **Switch-back guidance**: if ODialer recording is essential, set ODialer
  as the default phone app again (Settings → Apps → Default apps → Phone
  app). Only one app holds the phone role; ODialer will not keep recording
  in the background while Halo is default.

## How to re-verify on the real device (Phase 0/6 checklist)

Record in `docs/device-compatibility.md` once the OnePlus 13 is connected:

1. Exact model, Android API level (`ro.build.version.sdk`), ColorOS build,
   region — do not infer API from the ColorOS marketing name.
2. ODialer recording behavior with a consenting test participant (both sides
   audible? announcement played? files exportable?).
3. Whether ODialer-exported files are visible via SAF from Halo.
4. Only if an official OPlus developer contract appears: verify eligibility,
   then test earpiece/speaker/Bluetooth/VoLTE/Wi-Fi/both SIMs with both sides
   audible before enabling any provider. Until then, ship unavailable.
