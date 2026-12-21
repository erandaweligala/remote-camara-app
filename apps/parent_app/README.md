# parent_app

Flutter parent app (Android first). Sign in, create a family, add children, pair a child's phone with a
short-lived QR/code, confirm or reject the device, view device status, unlink.

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080   # Android emulator -> backend on host
flutter test
FS_E2E_BASE_URL=http://localhost:8080 flutter test test/backend_contract_test.dart   # needs a running backend
```

Structure: `lib/core` (API, token storage, auth interceptor, router, providers) and `lib/features/<feature>`.
