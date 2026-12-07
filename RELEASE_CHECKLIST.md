# Smart Forex Mobile App — Store Release & QA Checklist

## 1. Android Signing Setup (Play Store `.aab` / `.apk`)
1. Generate an upload keystore (keep it backed up safely outside the repo):
   ```bash
   keytool -genkey -v -keystore android/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
2. Copy `android/key.properties.example` to `android/key.properties` and fill in your passwords/alias.
3. Build an obfuscated release App Bundle (or APK for sideload testing):
   ```bash
   flutter build appbundle --release --obfuscate --split-debug-info=build/symbols
   flutter build apk --release --obfuscate --split-debug-info=build/symbols
   ```
   Upload `build/app/outputs/bundle/release/app-release.aab` to Google Play Console (and retain `build/symbols` to deobfuscate stack traces).

## 2. iOS Signing & Archive Setup (App Store)
1. Open `ios/Runner.xcworkspace` in Xcode on macOS, select your Apple Developer Team under **Runner -> Signing & Capabilities**, and confirm Bundle Identifier `online.smartforex.smartForex` (or your registered App ID).
2. Confirm `NSFaceIDUsageDescription` (`ios/Runner/Info.plist`), opaque `AppIcon.appiconset` icons, and `LaunchScreen.storyboard` match in Xcode.
3. Build obfuscated IPA:
   ```bash
   flutter build ipa --release --obfuscate --split-debug-info=build/symbols
   ```

## 3. Compliance & Final Real-Money Physical Device QA
- [ ] Keep **Practice mode ($1,000+)** accessible cleanly for App Review reviewers (already enabled via Login / Register).
- [ ] Verify risk warning & DIFC/DFSA counterparty disclosures load on `/about` and Dashboard footer.
- [ ] Verify Biometric App Lock (`Account -> Biometric app lock`) prompts Fingerprint/Face ID on cold restart.
- [ ] Verify Real USDT TRC-20 deposit invoice (`Wallet -> Real -> Add Real Funds (USDT)`), confirmation state transition from Practice to Live Real, and `Withdraw USDT` (`POST /api/exit-request`) on device.
- [ ] Verify `POST /api/signup/verify` code entry if email verification is active on the server.

## 4. Sharing Updates Directly With Friends (Without Play Store)

This app automatically checks `https://github.com/Khushboo-79/Smart-forex-app` for updates whenever it opens:
- Primary URL: `https://github.com/Khushboo-79/Smart-forex-app/releases/latest/download/version.json`
- Fallback URL: `https://raw.githubusercontent.com/Khushboo-79/Smart-forex-app/main/version.json`

### How to Push a New Update to Everyone
1. Increment `version` in `pubspec.yaml` (for example, `1.0.0+1` -> `1.0.1+2`).
2. Build the signed obfuscated APK:
   ```powershell
   flutter build apk --release --obfuscate --split-debug-info=build/symbols
   ```
3. Compute its SHA-256 hash:
   ```powershell
   (Get-FileHash build\app\outputs\flutter-apk\app-release.apk -Algorithm SHA256).Hash.ToLower()
   ```
4. Update `version.json` (`latest_version`, `latest_build`, `apk_url`, `sha256`, `notes`, and optionally `force_update: true`).
5. Create a new Release (e.g. `v1.0.1`) at `https://github.com/Khushboo-79/Smart-forex-app/releases/new` and attach **both** `build/app/outputs/flutter-apk/app-release.apk` and `version.json` (and commit `version.json` to `main`).
6. Every friend who already installed V1 will see the green **"Update v1.0.1 available · Tap to download & install"** notification bar automatically and upgrade in place.
