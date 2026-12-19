# Privacy

Halo Dialer is offline-first: **the app declares no `INTERNET` permission**,
has no account system, no ads, and no analytics SDKs. The ML Kit segmentation
model is bundled in the APK, so poster processing never uploads photos.

## Data inventory (all on-device)

| Data | Stored where | Notes |
|---|---|---|
| Call state | In-memory Kotlin repository | Ephemeral session UUIDs; never persisted, never logged with numbers |
| Contact preferences, favorites, preferred SIM, blocklist, notes | `halo.db` (app-private SQLite) | Numbers stored only as part of your own prefs/blocklist |
| Poster projects | `halo.db` row + files in `files/posters`, `files/masks`, `files/poster_sources` | App-private; atomic writes |
| Imported recordings | `files/recordings`, AES-256/GCM encrypted with an Android Keystore key | Plaintext only transiently in cache during user-initiated play/export |
| Settings | `halo.db` kv table | Theme, glass, SIM default, lock-screen privacy, speed dial |
| Backup | Zip file **you** place via the storage picker | Contains posters/prefs/settings/blocklist — treat like a password vault |
| Diagnostics | On-screen/redacted copy only | Model/API/role/permission booleans + account *labels*; **no** numbers, names, or audio |

## Permissions (each justified, requested just-in-time)

| Permission | Why | If denied |
|---|---|---|
| `CALL_PHONE` | Place calls via Telecom | Calls from Halo are blocked with an explanation; onboarding re-requests |
| `READ_CONTACTS` / `WRITE_CONTACTS` | Names, favorites, ringtone field | Numbers show as numbers; calling still works |
| `READ_CALL_LOG` / `WRITE_CALL_LOG` | Recents list; explicit delete in Recents | Recents shows a permission empty-state |
| `POST_NOTIFICATIONS` | Call notifications/FSI fallback | Diagnostics flag it; system UI still rings |
| `USE_FULL_SCREEN_INTENT` | Lock-screen incoming call presentation | Notification fallback path |
| `MODIFY_AUDIO_SETTINGS`, `WAKE_LOCK` | Audio routing; proximity screen-off during calls | Managed lifecycle, released at hangup |
| `READ_PHONE_STATE` | Phone-account (SIM) enumeration | SIM chooser unavailable; system choice used |
| `BLUETOOTH_CONNECT` | Bluetooth audio endpoint naming (API 31+) | BT endpoint may show generically |

Photo selection uses the Android **Photo Picker** (no broad gallery/storage
permission). Recording import/backup use the Storage Access Framework —
Halo never reads other apps' private storage.

## Sharing & exports

Nothing is uploaded automatically. The only outbound paths are ones you
initiate: exporting a decrypted recording copy, exporting a backup zip, or
copying redacted diagnostics. Poster files are never world-readable; intents
used for SAF are explicit-component and session-validated.
