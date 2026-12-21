# child_app

Flutter child app (Android first). Pair by scanning the parent's QR or typing the code, review exactly
what is requested before agreeing, wait for the parent's confirmation, see what is shared (nothing yet in
this milestone), and unlink at any time.

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
flutter test
```

The device credential is kept only in secure storage (Android Keystore). Camera permission is used only for
QR scanning.
