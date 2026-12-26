# CivicLens Android App (Flutter + Dart)

**Developed by Aniket**

Android companion app for **CivicLens**, sharing the same FastAPI + PostgreSQL backend as the web app so all 4 roles (`citizen`, `field_worker`, `authority`, `admin`) see real-time data across mobile and web.

## Supported Roles
- **`citizen`**: Feed, Map, Report (Camera/Gallery, EXIF-free compression, Voice-to-Report EN/HI, AI Auto-Detect, 250m Duplicate Check, Offline Draft Queue), Upvote, Comments, Timeline, Confirm Fix / Reopen.
- **`field_worker`**: Everything above + **My Jobs** tab, status updates, camera **Proof-of-Fix** upload, Google Maps directions, Biometric Lock.
- **`authority` & `admin`**: Everything above + **Assign Crew**, **City Intelligence** analytics & Weekly Digest, **CSV Export** via Android Share Sheet, reopen any resolved issue.

## Local Configuration (No URLs or Keys Hardcoded!)
Copy `env.example.json` to `env.json` (gitignored!) and fill in your private backend details locally:
```json
{
  "API_URL": "https://YOUR-API-GATEWAY-URL",
  "API_KEY": "YOUR-API-KEY"
}
```

Then run or build:
```powershell
flutter run -d <DEVICE_ID> --dart-define-from-file=env.json
flutter build apk --release --dart-define-from-file=env.json
flutter test
```

## Public-Release Security Checklist
- Never commit `env.json`, `.env`, API keys, server signing secrets, or release keystores (`.jks` / `key.properties`) to Git — all are ignored in [.gitignore](.gitignore).
- `android:allowBackup="false"` and `android:usesCleartextTraffic="false"` are enabled in [AndroidManifest.xml](android/app/src/main/AndroidManifest.xml) to block unencrypted HTTP and off-device backups.
- Always keep `applicationId = "com.civiclens.app"` and bump `+BUILD_NUMBER` in `pubspec.yaml` for every update so Android upgrades in-place without losing user data.

See **[LEARN_FLUTTER.md](LEARN_FLUTTER.md)** for the beginner React → Flutter guide.
