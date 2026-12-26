# Free Release & Update Guide (GitHub Releases — ₹0 Cost)

**Developed by Aniket**

Follow these steps whenever you want to publish CivicLens or ship a new update so existing users upgrade **in-place without losing logins, settings, or offline drafts**.

---

## Step 1 — Create Your Private Signing Keystore (ONE TIME ONLY!)
Choose your own strong password and keep this file backed up safely (never commit it to Git — it is already in `.gitignore`):

```powershell
keytool -genkey -v -keystore c:\CivicLens-App\android\upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then create `c:\CivicLens-App\android\key.properties` (also gitignored):
```properties
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=upload
storeFile=upload-keystore.jks
```
`android/app/build.gradle.kts` automatically detects `key.properties` and signs your release APK with it!

*(If you lose this `.jks` file, Android won't allow future APKs to update over older installs — always keep a safe backup.)*

---

## Step 2 — Configure `env.json` (Gitignored)
```json
{
  "API_URL": "https://YOUR-API-GATEWAY-URL",
  "API_KEY": "YOUR-API-KEY",
  "UPDATE_REPO": "Aniket-8314/CivicLens-App"
}
```
- `UPDATE_REPO` enables the free **Check for Updates** popup via GitHub Releases!
- Leave `UPDATE_REPO` empty (`""`) if your repo isn't public yet.

---

## Step 3 — Bump Version & Build Release APK
For every new update, edit **`pubspec.yaml`** (and matching `AppConfig.appVersion` / `buildNumber`):
```yaml
version: 1.3.0+5   # Always increase the number after +!
```

Build the compact, obfuscated **release APK** (recommended — cuts size from ~62 MB to ~22 MB per phone and protects Dart code):
```powershell
cd c:\CivicLens-App
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols --dart-define-from-file=env.json
```
*(Most modern Android phones use `app-arm64-v8a-release.apk` inside `build\app\outputs\flutter-apk\`. Keep `build\symbols` private to decode crash traces later.)*

Your universal APK (if you prefer one file for all phones) can be built with:
```powershell
flutter build apk --release --obfuscate --split-debug-info=build/symbols --dart-define-from-file=env.json
```

---

## Step 4 — Publish for Free on GitHub Releases
1. Open your GitHub repository → **Releases → Draft a new release**.
2. Create a tag matching your version (e.g., **`v1.3.0`**).
3. Upload **`CivicLens-v1.3.0.apk`** as a release asset.
4. Write short release notes & click **Publish release**.

Every user with `UPDATE_REPO` configured will automatically see **"Update Available"** inside CivicLens and can tap **Download** to install right over their old version with zero data loss!

*(Tip: You can also paste that GitHub Release download URL into a **"Download Android App"** button on your website for 100% free hosting!)*
