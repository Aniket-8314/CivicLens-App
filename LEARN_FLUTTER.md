# Learn Flutter Through CivicLens (For React + FastAPI Developers)

You already know how CivicLens works with React and FastAPI! Here is a simple map from what you already know to every new Flutter/Dart concept used in `c:\CivicLens-App`.

---

## 1. Quick Translation Table (React → Flutter)

| Concept | Your Web App (React + JS) | This Android App (Flutter + Dart) |
| --- | --- | --- |
| UI building block | Component (`function Card()`) | **Widget** (`class IssueCard extends StatelessWidget`) |
| Local state | `useState()` | `StatefulWidget` + `setState(() { ... })` |
| Lifecycle on mount | `useEffect(() => ..., [])` | `initState()` (and `dispose()` for cleanup) |
| Global state / Context | `AuthContext`, `LanguageContext` | **Riverpod** (`Provider`, `StateNotifierProvider`) |
| HTTP client | Axios (`api.js`) | **Dio** (`lib/core/network/api_client.dart`) |
| Routing | React Router v7 | **go_router** (`lib/core/router/app_router.dart`) |
| Packages file | `package.json` | `pubspec.yaml` (`flutter pub get` = `npm install`) |
| Map | React Leaflet | `flutter_map` + `flutter_map_marker_cluster` |
| Charts | Recharts | `fl_chart` |
| Offline drafts | `localStorage` JSON | **SQLite** (`sqflite`) + permanent photo folder |
| Token storage | `localStorage.getItem('token')` | **Android EncryptedSharedPreferences** (`flutter_secure_storage`) |
| Layout CSS | Flexbox (`flex-row`, `flex-col`) | `Row`, `Column`, `Stack`, `Expanded`, `Padding` |
| Async calls | `async / await` + `Promise` | `async / await` + `Future<T>` |

---

## 2. How Widgets Work (3 Types You Need to Know)

1. **`StatelessWidget`**: Never changes its own data. Example: [issue_card.dart](lib/features/issues/presentation/widgets/issue_card.dart).
2. **`StatefulWidget`**: Holds local UI state (like a slider drag or form input). Calling `setState()` tells Flutter to redraw that widget. Example: [before_after_slider.dart](lib/features/issues/presentation/widgets/before_after_slider.dart).
3. **`ConsumerStatefulWidget` (Riverpod)**: Same as `StatefulWidget`, plus `ref.watch(...)` (rebuilds when global state changes) and `ref.read(...)` (calls an action inside button presses). Example: [feed_screen.dart](lib/features/issues/presentation/feed_screen.dart).

---

## 3. How Android App Updates Work Safely (Zero Data Loss!)

You asked: *"make it like its new update or version came and there should be no effect when updating"*.
Here are the **5 golden rules** built into this project so users never lose logins, drafts, photos, or settings when updating:

1. **Same `applicationId` forever**: Always keep `com.civiclens.app`. If it changes, Android installs a *second* app instead of updating.
2. **Same signing keystore forever**: Keep your release `.jks` keystore file backed up safely (never commit it to Git — it is in `.gitignore`). Android only allows an in-place update if signed with the exact same key.
3. **Bump `version` in `pubspec.yaml`**:
   - Format: `MAJOR.MINOR.PATCH+BUILD_NUMBER` (currently `1.0.0+1`).
   - Next update: `1.1.0+2`, then `1.1.1+3`, etc. Android requires the number after `+` (`versionCode`) to strictly increase.
4. **Non-destructive local DB migrations** (`lib/core/storage/app_database.dart`):
   - SQLite keeps `dbSchemaVersion`. When you add a column in a future version, bump `1 → 2` and write `ALTER TABLE ... ADD COLUMN ...` inside `_onUpgrade`.
   - **NEVER** call `DROP TABLE` during an update!
5. **Versioned preferences & forward-compatible JSON**:
   - [app_migration_service.dart](lib/core/storage/app_migration_service.dart) runs on launch, remembers `meta_last_build_number`, fills defaults only for missing keys, and shows a subtle "Updated to vX.Y.Z — your account & drafts are safe" message.
   - All `fromJson()` methods use null-safe defaults so new backend fields never crash older app versions.

---

## 4. What's New in Mobile Compared to Web

* **Runtime Permissions**: On Android, you must ask the user before using Camera, GPS, Microphone, or Fingerprint (already handled in `location_utils.dart` and `android_reference/AndroidManifest.xml`).
* **Emulator URL**: Inside an Android emulator, `localhost` means the emulator itself! Use **`http://10.0.2.2:8000`** to reach your Windows PC's FastAPI server. On a real phone over Wi-Fi, use your PC's IP (e.g., `http://192.168.1.10:8000`).
* **Gateway Security**: Never put server signing secrets inside Flutter code. Anyone can unzip an APK and read strings inside it. Pass `API_URL` and `API_KEY` via a gitignored `env.json` (`--dart-define-from-file=env.json`).
* **Persistent Photos**: Offline draft photos are saved in `documents/draft_photos/` (not cache) so Android's storage cleaner never wipes them before sync.
* **Native Features Added**: Before/After photo comparison slider, Voice-to-Report (EN/HI), Turn-by-Turn Google Maps directions button, Biometric Staff Lock, Share CSV sheet, and deep link intent filter (`civiclens://issues/42`).

---

## 5. How to Install Flutter & Run This App (Windows)

Flutter & Android Studio are not yet installed on this PC. Once you want to run it on an emulator or your phone:

1. **Install Flutter SDK** (official zip or via `winget`):
   ```powershell
   winget install Google.Flutter
   ```
   (Or download from https://docs.flutter.dev/get-started/install/windows/mobile and extract to `C:\src\flutter`, then add `C:\src\flutter\bin` to your PATH.)
2. **Install Android Studio** (includes the Android SDK & Emulator):
   ```powershell
   winget install Google.AndroidStudio
   ```
   Open Android Studio once → install the Android SDK + create an Android Emulator (Virtual Device).
3. **Verify setup**:
   ```powershell
   flutter doctor
   ```
4. **Generate the exact version-matched Android runner folder** (keeps all files in `lib/` untouched!):
   ```powershell
   cd c:\CivicLens-App
   flutter create --platforms=android --org com.civiclens --project-name civiclens_app .
   Copy-Item .\android_reference\AndroidManifest.xml .\android\app\src\main\AndroidManifest.xml -Force
   ```
5. **Download packages & run tests**:
   ```powershell
   flutter pub get
   flutter test
   ```
6. **Run the app** (connect your phone with USB debugging or start an emulator):
   ```powershell
   flutter run --dart-define=API_URL=http://10.0.2.2:8000
   ```
   When you're ready to release an update APK:
   ```powershell
   flutter build apk --release --dart-define=API_URL=https://your-mobile-gateway.example.com
   ```
