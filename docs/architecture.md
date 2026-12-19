# Architecture

Halo Dialer follows the mega-spec §2: Flutter for app screens, Kotlin as the
authoritative owner of telephony state, one native-owned database, and a
typed platform bridge. Critical call paths never depend on Flutter startup,
the poster renderer, or ML inference.

## Layers

```text
Flutter (lib/)
  app/            MaterialApp, named routes, shell (IndexedStack tabs + glass bar)
  design_system/  tokens, themes (light/dark/AMOLED), GlassPanel, avatars,
                  SIM-chooser + placeCallWithSimChoice helper
  platform/       HaloBridge (MethodChannel + EventChannel), Riverpod providers
  core/           DTOs (capabilities, snapshots, contacts, call log, settings)
  features/       keypad, contacts, recents, favorites, call_preview,
                  poster_studio, recording_library, spam (via settings/contacts),
                  settings, onboarding

Kotlin (android/.../com/halodialer/app/)
  MainActivity            Flutter host; ACTION_DIAL capture (never auto-calls)
  telecom/                HaloInCallService, CallRepository (state authority),
                          RoleHelper, HaloCallScreeningService, CallModels
  callui/                 IncomingCallActivity / OngoingCallActivity (Views)
  notifications/          CallNotifier (CallStyle/FSI), CallActionReceiver
  contacts/               ContactsRepository (ContactsContract + CallLog),
                          NumberNormalizer
  storage/                HaloDatabase (single native DB), PosterFiles, Backup (zip)
  segmentation/           ML Kit Selfie Segmentation (single-image, bundled)
  recording/              VaultCrypto (Keystore AES/GCM), providers, library
  bridge/                 HaloBridge (typed commands + capability/diagnostics)
```

## Key decisions (and why)

| Decision | Choice | Rationale |
|---|---|---|
| State authority | Kotlin `CallRepository` publishes immutable snapshots with a monotonic revision; Flutter never mutates its own copy | Spec §2.1/§5.2 — prevents divergent "fake" call UI |
| Bridge | `MethodChannel` + `EventChannel` (hand-rolled JSON maps) | Spec allows Pigeon *or* channels; channels avoid a codegen plugin version pin against Kotlin 2.4/AGP 9.1. Contract is documented below and typed in Dart (`HaloBridge`) |
| Database | One native SQLite DB via `SQLiteOpenHelper` (`halo.db`, versioned) | Spec *recommends* Room; a hand-written schema/migration path gives the same single-owner guarantees without KSP version churn against the pinned toolchain. Flutter reads/writes only through the bridge — no second DB |
| Settings | Same DB (`settings` kv table) | One owner, atomic with prefs/posters |
| Native call UI | Android Views built in code (no Compose) | Compose would need a BOM + compiler-plugin pairing against AGP 9.1/Kotlin 2.4; Views render instantly with zero extra deps and meet §5.3. Spec allows either |
| Navigation | Named routes + `IndexedStack` shell | Spec allows go_router *or equivalent*; named routes cover deep links (`/poster` args, `/call`, `/settings`) and `ACTION_DIAL` is injected into the keypad. Keeps tab/scroll state per §3.2 |
| State management | Riverpod (`NotifierProvider` settings, `FutureProvider` capabilities, `StreamProvider` call snapshots) | Spec §2.1 |
| Poster rendering | Flutter `CustomPainter` renders preview *and* export through one painter; export bytes cross the bridge once at save time; native UI loads the cached file | §4.6 pre-rendered asset; no ML/render work on the call path |
| Audio routing | `InCallService.requestCallEndpointChange` API 34+, legacy `setAudioRoute` below; only *confirmed* routes are ever shown as current | §5.2 |
| Dependencies | core-ktx **1.18.0** (1.19.1 requires compileSdk 37 > AGP 9.1 max 36), appcompat 1.7.1, ML Kit `segmentation-selfie:16.0.0-beta6` (bundled model — offline) | All versions verified against Maven/Google metadata on 2026-12-15; `pubspec.lock` + Gradle wrapper are committed in-tree |

## Bridge contract (spec §8 subset actually implemented)

MethodChannel `com.halodialer.app/bridge`:

- Capabilities/role: `getCapabilities`, `requestDialerRole`, `requestPermissions`, `getDiagnostics` (redacted)
- Calls: `getCallSnapshot`, `getPhoneAccounts`, `placeCall`, `answer`, `reject`, `disconnect`, `hold`, `unhold`, `merge`, `swap`, `setMute`, `requestAudioEndpoint`, `getAudioEndpoints`, `startDtmf`, `stopDtmf`
- Events: EventChannel `com.halodialer.app/call_events` streams snapshot lists; Dart ignores stale revisions and re-reads a full snapshot after reconnect
- Contacts/history: `queryContacts`, `lookupContact`, `queryCallLog`, `deleteCallLog`, `setContactFavorite`, `pickRingtone`, `setContactRingtone`
- Prefs/posters: `getContactPref`, `saveContactPref`, `getFavorites`, `savePoster`, `getPoster`, `listPosters`, `deletePoster`, `getPosterPath`, `activePosterPathForNumber`, `segmentImage`, `clearPosterCache`
- Spam/notes/settings: `getBlockedNumbers`, `blockNumber`, `unblockNumber`, `saveNote`, `getNotes`, `getSettings`, `saveSetting`
- Recording/backup: `getRecordingCapabilities`, `importRecording`, `listRecordings`, `playRecording`, `pauseRecording`, `resumeRecording`, `stopRecording`, `deleteRecording`, `exportRecording`, `exportBackup`, `importBackup`

Errors are typed: `roleMissing`, `permissionDenied`, `unsupported`, `staleCall`,
`noAccount`, `storageFull`, `modelUnavailable`, `systemRejected`, `unknown`.

## Data ownership

- **Call state** — Kotlin only (ephemeral session UUIDs).
- **Contacts/history** — Android providers (read-mostly; explicit writes only).
- **Posters/prefs/notes/blocklist/recordings metadata** — `halo.db` (native).
- **Poster/mask/source/recording files** — app-private `filesDir/{posters,masks,poster_sources,recordings}`; writes are atomic (tmp + rename).
- **Recording audio** — Keystore-encrypted vault files; plaintext exists only transiently in cache during playback/export.

## Failure philosophy

Every optional feature degrades to a working core: no poster → initials;
no contacts permission → numbers; no FSI → call notification; no ML mask →
manual masking or text-on-top; no recording provider → honest unavailable +
import library. Answer/reject/hangup are never blocked by any of the above.
