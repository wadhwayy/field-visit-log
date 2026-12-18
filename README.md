# Field Visit Log — Works Without Signal

An offline-first mobile app for field agents who visit small shops all day in areas with unreliable cellular signal. Every visit is written to local device storage first so nothing is lost when signal drops, and queued visits sync automatically with exponential backoff when connectivity returns.

## Demo

- [Watch iPhone 16 Pro screen recording (MP4)](https://github.com/wadhwayy/field-visit-log/raw/main/demo/demo.mp4) ([view file](./demo/demo.mp4))

## Run with one command

Prerequisites: [Flutter SDK](https://docs.flutter.dev/get-started/install) (tested with Flutter 3.41.6 / Dart 3.11.4).

```bash
flutter run
```

To target a specific available device (e.g., Chrome, macOS, Android emulator, or iOS simulator):

```bash
flutter run -d macos
# or on Chrome (fixed port keeps localStorage across restarts):
flutter run -d chrome --web-port=8080
```

Run the automated test suite:

```bash
flutter test
```

## What's built

### Core
1. **Today's Visits (`lib/screens/today_visits_screen.dart`)**
   - Displays today's visits sorted newest first, plus summary counts (`Today`, `Synced`, `Pending`).
   - Every visit clearly shows its sync state: `Pending`, `Syncing...`, `Synced`, or `Retry #N` (with error details and a manual `Retry` action).
   - Includes a live **Online / No Signal** toggle chip in the app bar and a network simulation menu (`Flaky signal (50% drop)` and `Simulate next sync failure`) so offline persistence and retry backoff can be tested immediately without toggling OS Wi-Fi.
2. **Log Shop Visit (`lib/screens/log_visit_screen.dart`)**
   - Form capturing **Shop Name** (required), **Outcome** (`Order Placed`, `No Order`, `Shop Closed`, `Follow-up Needed`), and **Note**.
   - Shows a clear offline reassurance banner when signal is off.
   - Saves to persistent local storage **before** attempting network sync so nothing is lost on drop-out or app restart.
3. **Persistence & Sync Engine (`lib/storage/visit_store.dart`, `lib/state/visit_controller.dart`, `lib/sync/sync_client.dart`)**
   - Persists visits across app restarts via `SharedPreferences` (`SharedPreferencesVisitStore`).
   - Recovers visits left in `SyncStatus.syncing` after an abrupt app kill/restart back to `pending`.
   - Uses a single-flight sync loop with client-generated visit IDs (`id`) as idempotency keys against `StubSyncClient`.
   - Retries transient server failures automatically using clamped exponential backoff (`2s -> 4s -> 8s -> 16s -> 32s`).

### Stretches included
- **Shop-front photo (`lib/utils/photo_helper.dart`)**: Optional photo attachment per visit via `image_picker` (camera/gallery) plus a built-in **Sample Photo** generator for testing on simulators/desktop without camera hardware. Photos persist locally and render as tappable thumbnails on Today's Visits.
- **Automated tests (`test/sync_engine_test.dart`, `test/widget_test.dart`)**:
  - Offline save -> app restart recovery -> automatic sync on reconnect.
  - Exponential backoff & retry on transient sync failures.
  - Crash recovery of interrupted `syncing` records.
  - Local day filtering for Today's Visits.
  - End-to-end widget test covering form validation, offline logging, and status transition to `Synced`.

## What I'd change / do next

1. **Move from `SharedPreferences` + base64 photos to SQLite (`drift` / `sqflite`) + local file storage**: Storing visits as a single JSON array with base64-encoded images is simple and cross-platform (including Web) for a 60-minute build, but won't scale once an agent logs hundreds of photos over weeks. Splitting visits into an indexed SQLite table and storing compressed image files on disk (uploading photos via presigned URLs/multipart before the visit JSON) would keep memory and disk I/O fast.
2. **Real OS connectivity & background sync**: Wire `connectivity_plus` for automatic network detection alongside `workmanager` (Android) / `BGTaskScheduler` (iOS) so pending visits continue syncing even when the app is backgrounded.
3. **Conflict resolution & server timestamps**: Add `updatedAt` / version vectors if edits to existing visits are introduced later.
