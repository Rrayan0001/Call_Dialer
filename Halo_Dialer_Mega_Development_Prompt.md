# HALO DIALER
## Mega development prompt & engineering specification

**Product:** Apple-inspired Android phone dialer and Contact Poster Studio  
**Primary test device:** OnePlus 13, user-reported ColorOS 17 firmware  
**Platform:** Android only, Flutter + Dart + native Kotlin  
**Delivery:** Complete buildable single repository, installable APK, source code, tests and documentation  
**Specification date:** 15 December 2026  
**Working name:** Halo Dialer (changeable)  
**Tagline:** Every call has a personality.

---

## 0. Instructions to the coding agent

You are a senior Android Telecom engineer, Flutter architect, motion designer, mobile security engineer and computer vision specialist. Build this application, not a website or a static UI demonstration. Use this document as the single product requirements source. Create all necessary files in the repository. If starting with an existing repo, inspect it and preserve working functionality before changing it.

The goal is a polished replacement for the default SIM phone dialer, with the visual craftsmanship of the Apple Phone app and iPhone Contact Posters, the everyday usability of ODialer, and an original poster editor offering real typography blending, subject masking and full-screen personalized calls.

Non-negotiable rules:

- Actual calls must be controlled through Android Telecom, not fabricated UI timers or simulated call states.
- Do not require root, an unlocked bootloader, a modified firmware, ADB grants, Shizuku, system permission bypasses, hidden API reflection, or an accessibility service to implement core calling or recording.
- Do not claim unsupported features work. In particular, automatic two-way cellular call recording is a conditional feature, not a guaranteed deliverable on stock ColorOS.
- Implement an honest capability system with actionable error states. A feature must remain unavailable until its required capability is verified.
- Keep all critical call paths independent of optional AI, networking, the poster renderer and Flutter startup.
- Never display a broken or blank screen because of missing images, fonts, SIM cards, permissions or models.
- The application must work offline after installation and any optional model setup. No mandatory login, server, advertisements, analytics SDK, paid API or cloud upload.
- Use original assets, licensed fonts and original product identity. Apple's interface is a design reference, not an authorization to distribute Apple logos, proprietary fonts or copyrighted assets.
- Use current stable compatible toolchains; verify dependency versions from official documentation, pin resolved versions, and commit the lockfile. Do not invent dependency versions or API methods.
- Run builds and available tests as implementation proceeds. Report honestly which tests ran, which did not, and which require a real phone. Do not substitute a visual mockup for a working application.

## 1. Product goals and scope

### 1.1 Core experience

A fast default Android phone application that handles incoming and outgoing cellular calls, call controls, dual-SIM selection, contacts, call history, favorites, speed dial and spam preferences. It must offer a full-screen contact image experience on incoming, outgoing and active calls. The user can design a unique poster for each contact, with their name layered behind the person's head, blended with the photo, or placed in front of the image.

### 1.2 Priority tiers

| Priority | Features |
|---|---|
| P0: essential | Default dialer role, real calls, native lock-screen incoming UI, call notification, call state, keypad, basic contact lookup, permission recovery, emergency handoff, hang up, audio routes, robust fallback |
| P1: signature | Apple-inspired design, contacts, recents, favorites, T9, dual SIM, static contact posters, AI segmentation, genuine text blend modes, typography controls, native cached poster display |
| P2: advanced | Multi-call, hold/swap/merge when available, speed dial, filters, manual masking, custom gestures, ringtones, backup, notes, local spam blocking, encrypted recording import and playback |
| P3: conditional/optional | OEM-authorized recording, consent-based recording preferences, transcription, local insights, animated posters, supported screening role, advanced local spam models |

P0 and P1 must be completed before investing heavily in P2/P3. No conditional module may block a phone call.

### 1.3 Hardware and firmware assumptions

- Main test target: OnePlus 13 with the ColorOS 17 build identified by the user. Do not assume OxygenOS and ColorOS variants behave identically.
- Verify actual OS build, Android API level, region, model number, installed dialer, available SIM accounts, role availability and background behavior on the device. Do not infer Android API level from the ColorOS marketing name.
- Proposed minimum Android API 29 (Android 10), subject to dependency requirements; raise it if required and document why. Compile/target against an appropriate current stable SDK and distribution requirements after verification.
- Support physical SIM/eSIM accounts as exposed by Telecom, dual SIM dual standby limitations, no SIM, airplane mode, Wi-Fi calling and VoLTE where the carrier/OS provides them. The app does not implement IMS or alter network bands.
- Test both unlocked and locked screens, gesture and three-button navigation, varying font scale, display sizes, orientations and battery restrictions.

## 2. Architecture and toolchain

```mermaid
flowchart TD
    U[Flutter application: keypad, contacts, recents, poster editor] --> B[Typed platform channel bridge]
    B --> K[Native Kotlin call repository and command dispatcher]
    T[Android Telecom framework] <--> S[Halo InCallService]
    S <--> K
    K <--> N[Native incoming and ongoing call UI]
    K --> F[Call notifications and audio routing]
    U --> P[Poster pipeline: segmentation, composition, cache]
    P --> D[Private poster files and shared native-readable metadata]
    D --> N
    U --> R[Recording capability and library]
    R --> X[Authorized provider only; otherwise import or unavailable]
```

### 2.1 Technology choices

| Layer | Preferred implementation |
|---|---|
| App screens | Flutter / Dart, Material primitives with original custom design tokens |
| State management | Riverpod or equivalent typed state management, select one |
| Navigation | go_router or equivalent, deep-link support |
| Native UI | Kotlin with Jetpack Compose or native Android Views for call-critical activities |
| Platform integration | Pigeon typed contracts preferred; alternatively MethodChannel + EventChannel |
| Telephony | RoleManager, TelecomManager, InCallService, Call, PhoneAccountHandle |
| Data | Room for shared native-readable app records, DataStore for small preferences |
| Contacts and history | Android ContactsContract and CallLog providers |
| Image editing | Flutter CustomPainter, Canvas, BlendMode, image transforms, selective shaders |
| AI | ML Kit Selfie Segmentation; optional subject segmentation or interchangeable local model |
| Private data | App-private files, Android Keystore-backed encryption for sensitive recordings |
| Testing | flutter_test, integration_test, JUnit, Android instrumentation and physical device tests |

Use Kotlin as the authoritative owner of active call state. Do not maintain independently mutable call states in Flutter. Room is recommended as the single database owner; Flutter reads and writes via typed native repository APIs. Do not create incompatible duplicate databases for posters or call metadata. Native cache access must be quick, resilient and independent of Flutter engine startup.

### 2.2 Suggested repository structure

```text
halo_dialer/
  README.md
  pubspec.yaml
  pubspec.lock
  analysis_options.yaml
  lib/
    main.dart
    app/                   # app shell, navigation, theme, onboarding
    core/                  # errors, settings, permissions, utilities
    platform/              # native contracts, channels, repositories
    design_system/         # glass widgets, tokens, motion, accessibility
    features/
      keypad/
      contacts/
      recents/
      favorites/
      call_preview/
      poster_studio/
        domain/
        data/
        rendering/
        segmentation/
        presentation/
      recording_library/
      spam/
      settings/
      backup/
  pigeons/                 # optional typed native contracts
  android/app/src/main/
    AndroidManifest.xml
    kotlin/com/halodialer/app/
      MainActivity.kt
      telecom/             # InCallService, call repository, commands, roles
      callui/              # incoming/ongoing activities and state
      notifications/
      audio/
      contacts/
      posters/
      recording/
      storage/
      bridge/
      diagnostics/
    res/
  assets/
    fonts/
    icons/
    demo_posters/          # licensed or original sample art only
    shaders/
  test/
  integration_test/
  docs/
    architecture.md
    device-compatibility.md
    recording-capability.md
    testing.md
    privacy.md
```

## 3. Visual system: Apple-inspired Liquid Glass

The design should be premium, precise, spacious, immersive and consistent across Flutter and native screens. Match the feeling of an iPhone Phone app and Contact Posters without copying proprietary branding. Avoid generic Material-looking cards, excessive gradients, thick borders, random shadows, crowded controls and animation overkill.

### 3.1 Visual tokens

| Token | Light | Dark / AMOLED |
|---|---|---|
| App background | #F5F5F7 | #000000 |
| Primary text | #111114 | #FFFFFF |
| Secondary text | #68686F | #A1A1AA |
| Accent | #007AFF | #0A84FF |
| Call action | #30D158 | #30D158 |
| Decline / destructive | #FF453A | #FF453A |
| Neutral glass | white, translucent | charcoal/white low-opacity tint |

Use a licensed system-like sans serif (Android system sans, Inter or another appropriately licensed font). Provide editorial serif and condensed display fonts for posters. Never bundle SF Pro unless a license explicitly permits this use. Keep color tokens editable, including per-contact text color and accent.

- Spacing: 4/8/12/16/20/24/32 dp scale.
- Buttons and touch targets: at least 48 dp; call controls 56–76 dp where space permits.
- Corners: 18–30 dp cards; full pill navigation and circular primary controls.
- Glass: clipped background blur, translucent tint, subtle edge highlight and optional distortion-inspired shader. Use solid contrast-safe fallback on low performance, reduced transparency or unsupported rendering.
- Motion: 120–180 ms press feedback, 220–350 ms navigation, 350–500 ms poster preview transitions; interruptible and disabled/reduced according to accessibility settings. No animation may delay answer or hangup.
- Use haptics for keypad and actions as configured; respect system settings and silent modes.
- Use edge-to-edge correctly with status/navigation insets, display cutouts and keyboard. Never cover emergency, answer, decline or hangup controls.

### 3.2 App navigation

Default floating glass bottom navigation: **Favorites / Recents / Contacts / Keypad**. Provide a visible settings entry. Optional unified calls layout with a search field and compact filters. Maintain tab state and scroll position. Support native back behavior, contact deep links and `ACTION_DIAL` links. Do not auto-place calls just because a dial intent includes a number.

### 3.3 Screen requirements

**Onboarding:** original logo and subtle animation; explain default dialer role; request the role through system UI; request permissions just in time; show current capability status; allow preview mode if role declined. No deceptive permission prompts. Allow switching back to ODialer or another default phone app through system settings.

**Keypad:** large number display, standard 3×4 keypad with ABC/DEF lettering, long-press zero for +, backspace and clear, paste number, T9 suggestions, contact creation shortcut, green call button, dual-SIM chooser. Preserve caret/editing behavior. Keypad tones respect system settings. In-call DTMF is separate from ordinary dialing feedback.

**Recents:** chronological grouped calls with contact/avatar, timestamp, SIM/account when known, missed/incoming/outgoing indicators, duration, search and filter; tap contact details or explicit call button; delete entries with confirmation and appropriate rights. Read OS call history rather than writing duplicate fake records.

**Favorites:** favorite contacts with compact poster thumbnails, reorder and remove, explicit call affordance. Speed dial configuration for digits 2–9 where desired; respect voicemail behavior on 1 if available.

**Contacts:** search, alphabetical index, favorites, phone labels, multiple numbers, add/edit through supported provider or system editor, share contact and contact-specific settings. Show local poster thumbnail, edit poster, ringtone setting, preferred SIM, notes and optional recording preference when supported. Handle contacts linked across accounts.

**Incoming call:** full-bleed poster, contact name with genuine depth effect, caller number/label when appropriate, incoming call status, SIM badge, decline and accept buttons, optional slide-to-answer on locked screen, accessible buttons as an alternative, message/reject and remind-me actions where supported. Unknown/private callers get a polished fallback. Preserve important status text even if artistic name is partially occluded.

**Outgoing call:** same visual language; accurate dialing/connecting/ringing status only where Telecom exposes it; cancel button; don't fabricate remote ring events. Transition smoothly to active screen.

**Active call:** poster or blurred image, readable contact name, elapsed connected time, mute, audio route, keypad, hold, add call, merge, swap when supported, prominent red hangup. Route picker distinguishes earpiece, speaker, wired and Bluetooth where available. Show capability-disabled controls with explanations. Recording button only if verified and consent conditions are met. Never confuse mute with recording.

**Multiple calls:** incoming call waiting, hold/answer, swap, merge/conference, individual call labels, ability to return to current call from notification. UI must map to real Telecom capabilities.

**Settings:** themes (light/dark/system/AMOLED), glass intensity, motion, haptics, layout, caller display privacy, SIM defaults, contact poster options, spam/blocking, recording availability, recording library, backup/restore, diagnostics, permissions and about.

## 4. Contact Poster Studio (signature feature)

### 4.1 Editor layout and workflow

Use an immersive editor with a live phone-sized canvas, compact translucent tool tray, undo/redo, reset, save and preview. Main tabs: Photo, Background, Text, Depth, Blend, Filters, Layout. Editing must never change the actual contact's name unless the user explicitly edits their contact record. A poster display name is separate.

1. Pick an existing contact or create a draft poster before assigning it.
2. Select a gallery photo through Android Photo Picker, take a photo if enabled, or select an original gradient/color template.
3. Normalize orientation, crop, position, scale, rotate and optionally mirror the image.
4. Generate a foreground subject alpha mask locally; offer manual selection/refinement.
5. Configure the contact name, subtitle and optional display text.
6. Apply text depth, blend mode, opacity, outline, colors and filters.
7. Preview incoming, outgoing, active and lock-screen privacy layouts.
8. Save a non-destructive poster project and a native-readable pre-rendered asset. Set as active for the chosen contact.

### 4.2 Layering and real depth effect

```text
TOP     Native call buttons / status labels (not baked into poster)
        Readability scrim or local contrast gradient
        Optional foreground typography for mixed-depth composition
        Foreground subject RGB with alpha mask, when depth is enabled
        Main contact name, rendered with chosen blend mode
BOTTOM  Background image or complete original photo, with filters
```

Render the photo and foreground mask with identical source transforms. A mask must stay aligned with the subject during zoom, crop, rotation and aspect changes. Depth off draws text above the complete photo. Depth on draws the name below the masked subject. Mixed depth allows selected words/layers to sit in front while others sit behind. Keep a separate readable caller identity in the native UI even if the poster name is obscured. Use an optional visibility warning when too much text is covered; don't silently alter the design.

### 4.3 AI segmentation and manual refinement

- Use ML Kit Selfie Segmentation single-image mode for portraits. Optional subject segmentation handles animals/objects or other foreground selections if supported; the subject model may require a download. Verify its offline readiness before use.
- Convert confidence masks to alpha, preserve hair edges, use configurable feathering, edge cleanup, and manual erase/restore brushes. Avoid a harsh cutout or halo.
- Provide subject selection for supported multi-subject models, or manual masking when unavailable. A portrait mask alone is not guaranteed to distinguish multiple people.
- Display a loading/error state with cancel and retry. Never block editing while model setup runs. Allow text-on-top mode without AI, and provide manual masking offline.
- Respect EXIF rotation, source dimensions, transparency, large JPEG/HEIC/PNG support through platform decoding where supported. Reject malformed files safely.
- Cache masks by source image hash and model/version settings. Run heavy decode and processing off the UI thread. Cancel stale requests when selecting another photo.

### 4.4 Genuine text blend modes

Support actual compositing, not a translucent text approximation masquerading as a blend mode. Modes: Normal/srcOver, Multiply, Screen, Overlay, Soft Light, Hard Light, Darken, Lighten, Difference, Exclusion, Color Dodge and Color Burn where supported. Use Flutter `BlendMode` and bounded Canvas `saveLayer`/`restore`, or a tested shader/compositor with an explicit background. Ensure the text blends against the intended backdrop rather than accidentally blending with transparent black or the entire call UI. Use an isolated group when needed; test exported output against preview.

Separate controls: opacity 0–100%; color picker (hex, palette and extracted colors); solid or linear/radial gradient fill; shadow color/offset/blur; outline width/color; text texture where supported; normal vs foreground-behind-subject positioning. Include presets such as Editorial Cream, Midnight, Chrome, Monochrome, Sunset, Cinematic Blue and Minimal White. Default to visually legible Normal or Soft Light only if suitable for the selected photo.

### 4.5 Typography and photo controls

- Font families: licensed sans, condensed, bold editorial, serif, script where legible; offer custom font import if implemented safely and license permits it.
- Weight, size, line spacing, letter spacing, alignment, case, line breaks, multiple text layers, text rotation, drag position and snapping to guides. Store positions as normalized coordinates.
- Image pinch zoom, pan, rotate, mirror, crop, reset; brightness, contrast, saturation, temperature, vignette, grain and blur. Filters: original, cinematic, monochrome, duotone, warm, cool and portrait.
- Background types: original image, alternate image, plain color, gradient and blurred image. Palette extraction runs locally.
- Layout presets: oversized name behind head, centered editorial, lower-third, vertical name, split typography, minimal small name.
- Safe-area guides for status bar, camera cutout and call controls. Support screen ratio changes with focal-point-aware crop.
- Undo/redo at meaningful gesture boundaries, bounded history, autosaved draft, duplicate, reset, discard confirmation. No destructive overwrite of the original photo.

### 4.6 Poster export and native rendering

Keep the source, optional mask and composition metadata for future editing. Render a flattened static poster without call controls; generate a smaller thumbnail and full-screen cached asset matched to device resolution. Prefer lossless PNG for masks and high-quality JPEG/WebP for opaque final posters; choose verified color-space behavior. Allow user-initiated high-resolution export (up to 2160×3840 if memory permits) and report actual output resolution. Do not decode enormous bitmaps on the call UI thread.

Native call UI loads the pre-rendered asset from private storage, uses a placeholder immediately, then switches to the cached image. If the file is absent or corrupt, fall back to initials/gradient. Never start ML inference during an incoming call. Save metadata and cache atomically, verify cache revision, and clean orphaned files. Support several named posters per contact, one active poster, plus global default for unknown callers. Optional video posters must be muted, bounded in resource use, stop when backgrounded and fall back to a static poster. Posters are local to this phone; they do not replace caller imagery on other people's iPhones or Android devices.

## 5. Android default phone integration

### 5.1 Role and manifest

Use `RoleManager.ROLE_DIALER` when available. Check `isRoleAvailable` and `isRoleHeld`; launch the system role request and re-check the actual role afterward. Re-check on resume and before privileged operations. When role is lost, stop role-dependent actions and offer a way to regain it. Never silently change the default.

Illustrative manifest fragments (integrate with Flutter-generated activity attributes; verify target SDK rules):

```xml
<uses-permission android:name="android.permission.CALL_PHONE" />
<uses-permission android:name="android.permission.READ_CONTACTS" />
<uses-permission android:name="android.permission.READ_CALL_LOG" />
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
<uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT" />

<!-- MainActivity must handle both forms of ACTION_DIAL. -->
<activity android:name=".MainActivity" android:exported="true">
    <intent-filter>
        <action android:name="android.intent.action.DIAL" />
        <category android:name="android.intent.category.DEFAULT" />
    </intent-filter>
    <intent-filter>
        <action android:name="android.intent.action.DIAL" />
        <category android:name="android.intent.category.DEFAULT" />
        <data android:scheme="tel" />
    </intent-filter>
</activity>
<service android:name=".telecom.HaloInCallService"
    android:permission="android.permission.BIND_INCALL_SERVICE"
    android:exported="true">
    <meta-data android:name="android.telecom.IN_CALL_SERVICE_UI" android:value="true" />
    <intent-filter>
        <action android:name="android.telecom.InCallService" />
    </intent-filter>
</service>
```

The system bind permission belongs on the service declaration, not a runtime request. Include a working launcher intent filter separately. Choose whether Halo or the system owns incoming ringing; omit `IN_CALL_SERVICE_RINGING` initially so the system owns ringing, or declare it only after implementing a robust ringtone lifecycle, DND/audio behavior and duplicate-ring prevention. Do not return a null binding or disable the InCallService to work around errors.

Request only necessary permissions: contact write for in-app writes if implemented, phone state or phone numbers only for documented account features that need them, call-log write only for explicit supported history edits, Bluetooth permission only for operations that need it, camera/mic only for specific supported features. Photo Picker avoids broad gallery access. Do not request protected call audio permissions as if they were grantable. For Play distribution, check restricted Call Log permissions and full-screen intent eligibility/declarations.

### 5.2 Native Telecom implementation

- `InCallService.onCallAdded` / `onCallRemoved` register and unregister `Call.Callback` for all managed calls. Maintain an immutable snapshot repository with a session-specific stable ID for each call object. Do not use a phone number as call ID.
- Map call state and capabilities from Telecom, including new, connecting, selecting phone account, dialing, ringing, active, holding, disconnecting and disconnected where applicable. Unknown states must remain safe.
- Route outgoing cellular calls through `TelecomManager.placeCall(Uri, Bundle)` after user action and validated input. Preserve legitimate `+`, `*`, `#` and supported dialing syntax. Do not intercept or execute special service codes without explicit user action and supported platform behavior.
- Use `Call.answer`, `reject`, `disconnect`, `hold`, `unhold`, DTMF methods and conference APIs according to current state and capability. Use supported reject-with-message API when available. Handle exceptions and asynchronous state changes.
- Use current call endpoint APIs on supported Android releases, with documented legacy `CallAudioState`/audio route fallback on earlier releases. Endpoint requests can fail; display confirmed route instead of optimistic fake state. Mute follows InCallService state.
- Multi-call repository identifies the foreground call, ringing call, held calls and conference children; no singleton assumptions.
- Use Telecom connection time when available for elapsed duration; use a monotonic clock while the session is active and resync upon lifecycle changes. Call UI never decides call ended based on a local timer.
- Respect emergency calling: always use platform Telecom routing and allow preloaded system dialer emergency handling. Do not apply posters, auto-rejection or recording policy to emergency paths in a way that obstructs them. Never perform unsolicited live emergency calls in tests.

### 5.3 Incoming notifications and locked screen

Implement a native incoming-call activity and ongoing call activity, with lock-screen display and screen-on behavior only where appropriate, using documented activity APIs. Use call-category notifications / `Notification.CallStyle` or compatible equivalents; high-importance incoming channel, appropriate full-screen PendingIntent where allowed, answer/reject actions, ongoing call notification and return-to-call action. Secure PendingIntents, use explicit internal components and validate session IDs to prevent stale actions. Handle denied notifications/full-screen eligibility with documented fallbacks and diagnostics. Respect DND, keyguard and privacy settings; don't attempt to bypass lock-screen authentication.

Use supported proximity behavior (including an appropriately managed proximity wake lock if needed and permitted) and release resources on call end, route changes and lifecycle termination. Never keep the screen on indefinitely. Test OEM battery optimization, background launches and process recreation. Provide user-facing ColorOS troubleshooting instructions based on actual observed settings, not fabricated menu names. If system behavior prevents guaranteed lock-screen presentation, document it and preserve working notification/call handling.

### 5.4 Dual SIM and contacts

Enumerate eligible Telecom phone accounts with supported APIs and permissions; show user-readable labels, not assumptions about SIM slot numbering. Store a preferred account per contact using an app-side mapping, validate on every call, and fall back to system selection if absent, disabled or ambiguous. Use `TelecomManager.EXTRA_PHONE_ACCOUNT_HANDLE` when the account is valid; let the system handle emergency routing. Handle eSIM switch, SIM removal, multiple identical labels and calls on different SIMs. Never force a SIM if the OS/carrier refuses it.

Use ContactsContract lookup keys, normalized phone numbers with region-aware comparison, and resilient matching. Handle private/restricted numbers and duplicate contacts without showing incorrect names or posters. Use a content observer and paginated/batched queries for recents/contacts. Refresh when data changes. T9 matches name and number, ranks favorites/recent calls and supports international names and digit input; debounce query and run large searches off the UI thread.

## 6. Call recording: OEM compatibility, consent and honest fallback

ODialer (`com.oplus.dialer`, published by ColorOS) advertises manual and automatic call recording. The user's phone reportedly supports recording without an announcement in ODialer. This is evidence of capability in that app, not proof a separately signed third-party APK can access the same audio path. Android documents protected permissions for direct voice-call audio capture. Holding the dialer role alone does not grant them. No supported public OPlus recording API for a custom dialer has been established in this specification.

### 6.1 Required compatibility investigation (before implementing recording)

1. Record device model, actual OS/API level, region/firmware and existing ODialer behavior with consenting test participants.
2. Review current official Android/OPlus developer documentation for any public and authorized recording or export integration. If an OEM interface exists, verify eligibility, signing/authorization, contract, consent and announcement behavior.
3. Check supported app capabilities through public APIs. The mere installation of ODialer, presence of a permission name, or successful dialer role request is not proof of audio capture rights.
4. Only integrate a provider if it explicitly authorizes the third-party app and works in a controlled consented test with both sides audible. Verify earpiece, speaker, Bluetooth, VoLTE, Wi-Fi calling and both SIMs separately.
5. Record findings in `docs/recording-capability.md`, including test method, firmware, limitations and results. If no authorized capture path exists, ship the recording library and import functionality, with native live recording clearly marked unavailable.

Do not try to circumvent protected permissions, manipulate another app, suppress required recording announcements, or abuse accessibility, microphone tricks, root or hidden interfaces. An announcement-free OEM mode may only be exposed if it is officially supported for this app, consistent with platform behavior and applicable consent rules; it must never be used to evade consent. This is not a promise of silent recording on stock firmware.

### 6.2 Recording provider abstraction

```kotlin
interface RecordingProvider {
    suspend fun capabilities(): RecordingCapabilities
    suspend fun start(request: ConsentedRecordingRequest): RecordingResult
    suspend fun stop(sessionId: String): RecordingResult
}
```

Define states: unavailable, unknown/untested, authorized-ready, recording, stopping, completed, failed. Separate `RecordingLibrary` from live capture. Default provider is `UnavailableRecordingProvider`; optional `AuthorizedOemRecordingProvider` only after evidence. Do not present a simulated provider in a production build. Use mocks only in tests.

Capabilities include manual recording, automatic recording, route support, consent/announcement requirements, provider identity and reason unavailable. Never treat recording silence, a zero-byte file, microphone-only audio or a one-sided file as successful two-way recording. Verify the provider's actual start/stop result; no fake red indicator or timer. Handle call ended before start, call waiting, provider failure, storage full and process death.

### 6.3 Recording feature requirements if authorized

- Manual record/stop within active call; visible recording status and appropriate notification. Recording off by default.
- Automatic recording preferences (all eligible calls, selected contacts, or unknown calls) only when provider supports it and applicable consent is obtained; configure per-contact opt-in/exclusions and a clear global off switch. A saved preference is not a substitute for any required consent at call time.
- Do not record emergency calls or restricted call types. Respect required notices and announcements, never suppress them.
- Local encrypted storage, duration, date, contact label/number, SIM when known, file size, provider provenance, retention policy, delete, play, seek, rename, explicit export/share and optional transcription.
- User-driven import via Android Storage Access Framework for recordings exported from ODialer or other apps. Do not access other apps' private storage or assume recordings are accessible. If files cannot be exported, explain that limitation.
- If desired, optional local-only transcription using a separately evaluated model; no automatic cloud upload. Mark transcription as potentially inaccurate and require explicit action before sharing.

### 6.4 Practical fallback for the OnePlus 13

If ODialer recording is essential and Halo cannot use an authorized provider, let the user switch back to ODialer as the default phone app. A normal Android device has only one default dialer role holder at a time; do not claim ODialer will keep recording in the background while Halo owns the role. Halo may continue to offer poster editing, contact browsing and supported import independently, but its native incoming screen cannot be guaranteed while another dialer is default.

## 7. Additional functionality

- **Spam screening:** Local blocklist and user-labeled spam, with transparent controls and undo. Advanced screening uses `CallScreeningService` and the separate screening role if available; comply with callback timing and platform restrictions. AI-based spam identification is optional, local, explainable and never claims certainty. Unknown numbers are not inherently spam; emergency calls and protected exceptions must not be blocked. No unconsented upload of contacts or call logs.
- **Call notes and reminders:** Save post-call notes to a contact or local call reference. Provide optional local reminders with user-selected time and notification permission; no background surveillance. Do not pretend Android exposes proprietary iPhone reminder actions; implement a supported local equivalent.
- **Gestures:** Configurable swipe answer/reject, double-tap or triple-tap shortcuts in the app, long-press quick actions. Destructive or call-ending gestures off by default. No system-wide gesture interception, hidden accessibility dependency or conflicts with navigation. Always provide accessible button equivalents.
- **Per-contact ringtone:** Use supported ContactsContract ringtone field or system ringtone picker with user authorization. Handle unavailable audio files and system DND. No bypass of silent mode.
- **Call insights:** Local call counts, missed-call trends, duration, favorite contacts and SIM distribution based on permitted call history. No deceptive scores or fake AI insights. Allow disabling and clearing analytics.
- **Private recording vault:** BiometricPrompt or device credential where supported; encrypted audio with Android Keystore-wrapped keys and authenticated encryption. Handle unavailable or invalidated keys explicitly. Biometrics must not delay normal call handling.
- **Backup and restore:** User-initiated archive containing poster projects, app preferences, favorites mapping, contact-specific settings and optionally recordings/notes. Use Storage Access Framework; version the format, validate manifest, checksums, paths and sizes; prevent path traversal and decompression bombs. Offer encrypted sensitive exports with clearly explained recovery. Never silently overwrite contacts or OS call history. Re-link restored poster settings to verified contacts. No cloud requirement.

## 8. Data model and platform contract

Use UUIDs for app-owned entities, schema migrations and transactions. Contact lookup keys may change; maintain verified normalized-number mapping as fallback without guessing ambiguous contacts. Call session IDs are ephemeral and distinct from OS call log IDs. Do not store full phone numbers in debug logs.

| Entity | Suggested fields |
|---|---|
| ContactPreference | id, lookupKey, verifiedNumbers, favoriteRank, preferredAccountRef, ringtoneRef, activePosterId, recordingPreference (conditional), updatedAt |
| PosterProject | id, contactRef, name, sourceAssetId, maskAssetId, canvasAspect, backgroundSpec, imageTransform, filterSpec, textLayers, depthMode, revision, createdAt, updatedAt |
| TextLayer | id, text, fontRef, fontWeight, normalizedPosition, sizeRatio, spacing, rotation, alignment, fillSpec, opacity, blendMode, depthPosition, shadowSpec, outlineSpec |
| PosterAsset | id, relativePath, mimeType, width, height, hash, revision, kind |
| Recording | id, sourceType, encryptedFileRef, callReference (optional), contactLabel, date, duration, verifiedProvider, consentMetadata (minimal), size, transcriptRef, retentionPolicy |
| CallNote | id, callRef, contactRef, note, createdAt, reminderRef |
| AppSettings | theme, glassIntensity, motion, haptics, privacy, preferredAccount, backupVersion |

Suggested typed platform calls (application interfaces, not Android API names):

```text
getCapabilities() -> DeviceCapabilities
requestDialerRole() -> RoleResult
getCallSnapshot() -> CallSnapshot
observeCallSnapshots() -> stream<CallSnapshot>
getPhoneAccounts() -> List<PhoneAccountDto>
placeCall(number, accountId?) -> CommandResult
answer(callId), reject(callId), disconnect(callId) -> CommandResult
hold(callId), unhold(callId), merge(callId), swap(callId) -> CommandResult
setMute(enabled), requestAudioEndpoint(endpointId) -> CommandResult
startDtmf(callId, digit), stopDtmf(callId) -> CommandResult
queryContacts(query, cursor?), queryCallLog(filter, cursor?) -> Page
savePoster(project, assets) -> SaveResult
getRecordingCapabilities() -> RecordingCapabilities
startAuthorizedRecording(callId, consentContext) -> RecordingResult
stopAuthorizedRecording(sessionId) -> RecordingResult
importRecording(uri) -> ImportResult
```

All commands validate current call/session/role and return typed errors (`roleMissing`, `permissionDenied`, `unsupported`, `staleCall`, `noAccount`, `storageFull`, `modelUnavailable`, `systemRejected`, `unknown`). Native events carry monotonic revision numbers; Flutter ignores older events and refreshes a complete snapshot after reconnect. No platform channel should transport raw multi-megabyte images repeatedly; pass private file references or bounded byte data. Dispatch UI operations on the main thread and disk/ML work on appropriate background dispatchers. Use coroutine cancellation and lifecycle-aware observers.

## 9. Privacy, security and reliability

- No mandatory internet permission for the core app. If optional model download or other feature requires network, document why, keep it optional and prevent contact/recording upload by default.
- Request role and permissions transparently; handle denial, revocation and app restart. Never demand every permission at startup.
- Protect app-private poster files, recordings and notes. Use narrowly scoped content URIs for export. Disable broad file sharing and unnecessary exported components. Validate all incoming intent data and external files.
- Lock-screen privacy modes: full poster and name, name only, or generic caller display where appropriate. Respect keyguard; do not open private vault or contact details without authorization.
- No real phone numbers, photos, recordings, contact names or transcripts in crash logs or diagnostic exports by default. Provide redacted local diagnostics and explicit export.
- Use Android-supported notification visibility settings; avoid duplicate rings and orphan notifications. Release media players, image buffers, sensors and wakelocks.
- Never prevent receiving/answering/hanging up calls when permissions for optional contacts, posters or recordings are missing. Preserve simple numeric fallback UI.
- Accessibility: TalkBack labels, correct focus order, minimum target sizes, high contrast, font scaling, reduced motion, non-color-only state indicators, accessible text for buttons, alternatives to swipe-only actions. Test native call UI as well as Flutter.
- Performance targets (measure on target phone, not guarantees): first native incoming UI within roughly 500 ms of app receiving call callback in normal warm conditions, immediate placeholder in cold conditions, smooth 60 fps editing on typical photos, no unbounded memory use, no ANRs in stress testing. Record actual measurements and conditions. Avoid running inference, DB migration or Flutter initialization on the critical answer path.

## 10. Build and implementation milestones

### Phase 0: Environment and capability audit

Inspect Flutter/Android SDK/JDK/Gradle versions, project dependencies, target firmware and API level. Create repository, CI-friendly commands, architecture decisions, permission inventory and test plan. Confirm role acquisition, notification/full-screen eligibility and public recording constraints. Record findings, not assumptions.

### Phase 1: Working native dialer vertical slice

Implement manifest, role flow, native InCallService, authoritative state, keypad, real outgoing calls, native incoming/active UI, notification actions, answer/reject/hangup, mute/routes, DTMF, basic account selection and emergency handoff. Verify process recreation and lock screen. Use minimal visual design until reliability passes.

### Phase 2: Premium Flutter experience

Build design system, onboarding, keypad, contacts, recents, favorites, T9, search, settings and bridge. Add glass treatments, themes and animations. Synchronize with native call UI styling. Add actual permission and empty states.

### Phase 3: Contact Poster Studio

Implement non-destructive model, photo import, transforms, typography, text blend modes, segmentation and manual refinement, preview modes, local persistence, thumbnail/cache rendering and per-contact assignment. Integrate cached poster into native screens; verify editor/live screen consistency.

### Phase 4: Advanced calling and utilities

Implement call waiting, multi-call management, SIM preferences, ringtone, speed dial, supported spam screening, custom gestures, notes, reminders and local call insights. Test every capability gate.

### Phase 5: Recording library and conditional provider

Implement import, encryption, playback, consent settings, deletion, optional transcription and backup. Integrate a live provider only if authorized and validated on the actual target firmware. Otherwise leave live recording disabled and fully document the limitation. Never hold up core release for unavailable recording.

### Phase 6: Release hardening

Physical OnePlus test matrix, automated tests, accessibility, privacy, memory profiling, battery and background behavior, release build, signed APK instructions, user guide, known limitations and recovery procedure. Address P0 bugs before release.

## 11. Test matrix and acceptance criteria

| Test | Expected result |
|---|---|
| Fresh install, accept/deny default role | Correct system flow, no fake role claim; preview mode if declined |
| Outgoing call from keypad/contact/recents/intent | Correct number and user-approved SIM; no duplicate or unintended call |
| Incoming call, app foreground/background/locked | Native UI or valid notification fallback; working answer/reject |
| Process death/cold start during call | Reconcile actual Telecom state, no stale buttons or duplicate notifications |
| Call waiting, hold, swap, conference | Real call state and available capabilities; correct targets |
| Earpiece/speaker/Bluetooth/wired, mute | Confirmed route and mute state; no fake toggles |
| In-call keypad | Correct DTMF start/stop; no stuck tone |
| Proximity and screen lock | Screen behavior appropriate; resources released at hangup |
| Two SIMs, eSIM change, disabled SIM, no SIM | Accurate account labels and fallback; no crash |
| Wi-Fi calling, VoLTE, airplane mode | Respect OS/carrier capabilities; actionable error states |
| Emergency handling | Verify routing implementation and safe test strategy; no live emergency test call |
| Contact permission denied/revoked | Numeric identity and generic poster; core calling works |
| Notification/full-screen access denied | Honest diagnostics and available system fallback |
| Unknown/private number and duplicate contacts | No false contact identity or incorrect poster |
| Large photo/EXIF/HEIC/low memory | Supported decode, orientation, bounded memory, recovery |
| AI segmentation: hair, edges, multiple people, model unavailable | Usable mask where possible; manual edit and depth-off fallback |
| Text depth on/off and mixed depth | Correct occlusion and transform alignment |
| Blend modes | Reference pixel comparisons for multiply/screen/overlay/soft light; not opacity substitutes |
| Editor undo/redo, save/reopen, rotate/crop | Non-destructive persistence; consistent preview and export |
| Poster cache absent or corrupt | Instant placeholder; call controls work |
| Large text/TalkBack/reduced motion | Readable, navigable and accessible controls |
| Recording provider unavailable | Record disabled with accurate explanation; import remains functional |
| Authorized recording (if available) | Consented test verifies actual two-sided audio, state, routes and stop behavior |
| Recording interrupted/storage full | Clear failure, no fake successful file, safe cleanup |
| Import/export, backup/restore, invalid archive | User-controlled access, validation, correct recovery |
| Role lost while app installed | No unsupported role-dependent actions; settings recovery |
| Release install and upgrade | Signed build installs; data and migrations correct |

Automated coverage: Dart domain tests, widget and golden tests for visual layout, image compositor pixel tests, repository/migration tests, fake Telecom adapter tests for command dispatch, Android instrumentation tests for native activities and permission flows where feasible. Mocks must be isolated to tests or clearly labeled preview builds. Emulator verification is not proof of real cellular or OEM recording capability. Keep a manual physical-device checklist with firmware, SIM/carrier, test steps, observed result and pass/fail/blocked status.

## 12. Setup, release and handover requirements

Deliver a complete repository with a Gradle wrapper, Flutter project, manifest, native Kotlin implementation, dependencies and all required assets. Do not commit signing secrets, credentials, real contact data or recording samples. Provide reproducible setup instructions, including exact tested versions.

Example developer commands (adapt to actual repository):

```bash
flutter doctor -v
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
adb devices
adb install -r build/app/outputs/flutter-apk/app-debug.apk
# After configuring release signing securely:
flutter build apk --release
```

ADB here is only for normal development installation/testing, not privilege grants. Provide signed release or explain signing requirements. For Play distribution, verify current call-log, contacts, call screening, full-screen notification and recording policies and declarations. Sideloading does not bypass Android protected permissions.

README must explain how to install, choose Halo as the default phone app, grant necessary permissions, configure per-contact posters, test real calls safely with consenting participants, import recordings if available, switch back to the original dialer, and uninstall. Include troubleshooting for actual observed ColorOS settings. Make a privacy notice and list dependencies/licenses.

Final coding-agent response must include: implemented modules, repository paths, build commands, artifact/APK location if actually generated, test results, physical-device verification status, known limitations, recording capability status, and any required manual setup. If unable to implement something, say so and leave a safe fallback, not a fake feature.

## 13. Definition of done

- A user can install the APK, request and obtain the default dialer role on a compatible device, dial a real number, answer incoming calls, control them and hang up.
- Core calling remains functional without network, AI models, recording support or configured posters.
- Main screens and native call screens share a polished, original Apple-inspired glass visual system.
- Contact Poster Studio supports actual image import, real photo transforms, editable typography, actual graphics blend modes, AI or manual masking, text behind/in front of a subject, saved multiple designs, and full-screen cached contact posters.
- Every promised conditional feature has an honest capability check. No claim of announcement-free automatic recording unless independently verified as authorized on the target phone.
- Source, tests, docs and build instructions are complete, and actual results are distinguished from planned work.

## 14. Official reference material

Consult these before implementation; APIs and policy may change. The first six were checked when preparing this specification. Further references are implementation starting points.

1. Android Developers, Build a default phone application: https://developer.android.com/develop/connectivity/telecom/dialer-app
2. Android Developers, InCallService: https://developer.android.com/reference/android/telecom/InCallService
3. Android Developers, TelecomManager: https://developer.android.com/reference/android/telecom/TelecomManager
4. Android Developers, Sharing audio input (privileged voice-call capture restrictions): https://developer.android.com/media/platform/sharing-audio-input
5. ColorOS, ODialer official listing (manual/automatic recording and consent note): https://play.google.com/store/apps/details?id=com.oplus.dialer
6. Google ML Kit, Selfie Segmentation for Android: https://developers.google.com/ml-kit/vision/selfie-segmentation/android
7. Google ML Kit, Subject Segmentation for Android: https://developers.google.com/ml-kit/vision/subject-segmentation/android
8. Android RoleManager: https://developer.android.com/reference/android/app/role/RoleManager
9. Android CallScreeningService: https://developer.android.com/reference/android/telecom/CallScreeningService
10. Android call notifications: https://developer.android.com/develop/ui/views/notifications/call-style
11. Android Photo Picker: https://developer.android.com/training/data-storage/shared/photopicker
12. Android Keystore: https://developer.android.com/privacy-and-security/keystore
13. Flutter platform channels: https://docs.flutter.dev/platform-integration/platform-channels
14. Flutter BlendMode: https://api.flutter.dev/flutter/dart-ui/BlendMode.html
15. Flutter fragment shaders: https://docs.flutter.dev/ui/design/graphics/fragment-shaders
16. Apple Human Interface Guidelines (visual inspiration): https://developer.apple.com/design/human-interface-guidelines/
17. Google Play policy on SMS and Call Log permissions: https://support.google.com/googleplay/android-developer/answer/10208820

---

**Start implementation with Phase 0, then the native dialer vertical slice. Prioritize call reliability first, design craftsmanship second, and conditional enhancements third. Deliver a real Android application rather than a prototype.**
