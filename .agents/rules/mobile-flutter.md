---
paths:
  - "mobile/**"
  - "lib/**"
  - "android/**"
  - "ios/**"
  - "pubspec.yaml"
---

# Mobile, Flutter, Android & Edge AI Standards

> This rule activates automatically ONLY when an AI agent reads or modifies Flutter, Kotlin/Android, or edge-AI mobile files.

---

## 1. Windows Cross-Drive Gradle & Flutter Test Invariants
* **Cross-Drive Kotlin Cache Fix:** When `D:\Projects\...` runs Gradle while `%USERPROFILE%\.gradle` or pub cache sits on `C:\`, set `kotlin.incremental=false` in `android/gradle.properties` to prevent `IllegalArgumentException: this and base files have different roots`.
* **Flutter Widget / Unit Tests (`sqflite_common_ffi`):** Always initialize tests with `databaseFactory = databaseFactoryFfiNoIsolate` (instead of `databaseFactoryFfi`) inside Flutter headless tests so background isolate spawn never hangs.
* **CI Gradle Wrapper Verification:** Ensure `android/gradle/wrapper/` and `gradlew` carry executable permissions cleanly before pushing CI workflows.

---

## 2. Live Android Device Debugging & XOS Resilience
* **ADB Reverse Keepalive:** On Windows with USB-connected Android devices (Infinix GT 20 Pro / Android 14-16), use `adb -a nodaemon server` or verify `adb reverse tcp:PORT tcp:PORT` stays active before blaming backend endpoints.
* **Android 14/15/16 Foreground & Alarm Invariants:**
  - Declare `FOREGROUND_SERVICE_SPECIAL_USE` / `USE_FULL_SCREEN_INTENT` explicitly where alarms or focus shields run.
  - Enforce deterministic `requestCode` per reminder/alarm, single-session focus guards, and graceful fallbacks on Android Go or restricted devices.
* **Dark Mode & Offline First:** Default UI to `#09090b` dark slate palette; persist mutations locally in SQLite (`sync_status`) before attempting cloud delta sync.

---

## 3. Edge AI / TFLite Vision Invariants
* **Runtime Operator Versioning:** Verify `tflite_flutter` and TensorFlow trainer opset compatibility on-device (`Unable to create interpreter` check) before releasing `.tflite` weights.
* **Input Range & Heuristic Guardrails:** Confirm normalized float range (`[0, 1]` vs `[-1, 1]`) strictly matches training preprocessing, and test any biological/heuristic out-of-distribution gate on positive + negative field samples so heuristics do not suppress valid neural classifications.
