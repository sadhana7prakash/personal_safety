# Personal Safety & Emergency Response Assistant (Voice SOS – Member 4)

**Domain 10 – Team 9B**  
This is a **complete, standalone, ready-to-run Flutter project** with Android, iOS, Web, and Windows support already configured, including `RECORD_AUDIO`, `INTERNET`, `RecognitionService`, and iOS microphone/speech permissions pre-added.

## How to Open & Run in VS Code

1. **Extract** `personal_safety_app.zip` anywhere on your computer (e.g., `C:\Users\KiTE\Projects\personal_safety_app`).
2. **Open the extracted folder in VS Code** (`File → Open Folder → personal_safety_app`).
3. **Open the VS Code terminal** (`Ctrl + ~`) and run:
   ```powershell
   flutter pub get
   flutter run
   ```
   *(Or connect your phone/emulator and press **F5**!)*

> **Real Microphone Testing:** Connect a physical Android or iOS phone for real voice recognition (iOS Simulators and some AOSP emulators lack speech services). On any emulator or desktop, use the built-in **Test Phrase Detection** simulator inside **Voice SOS Settings**!

## Run Unit Tests
```powershell
flutter test
```

## Features Included (Member 4)
- **Default Emergency Keyword:** `"Help me"` (locked with a `Default` badge so it cannot be accidentally deleted).
- **Custom Emergency Keywords (CRUD):** Pre-seeded with `"Save me"`, `"Emergency"`, and `"I need help"`, plus Add / Edit / Toggle / Delete with validation.
- **Explicit Opt-In Foreground Listening:** Starts only when toggled ON and microphone permission is granted. Automatically restarts OS speech sessions after silence timeouts while open.
- **OS-Compliant Lifecycle:** Pauses cleanly when the app goes to the background and resumes when brought back to the foreground.
- **False-Alert Prevention:** Whole-token boundary matching (e.g. `"helpful"` will NOT match `"help"`), Strict/Balanced/Sensitive modes, confidence gating, cooldown timer (5–60s), and optional finalized-speech-only mode.
- **Clean Mic Handoff to Member 3:** Immediately releases the mic when SOS activates so audio/video recording has exclusive access.
- **Member 5 5-Second Confirmation Screen:** `Cancel SOS`, `Proceed`, and auto-proceed at `00` with generated SMS message & Member 6 backend JSON preview.
- **Firebase Ready:** Starts with local `shared_preferences` storage. To connect Member 6's Firebase Firestore later, see [INTEGRATION_CONTRACT.md](INTEGRATION_CONTRACT.md).
