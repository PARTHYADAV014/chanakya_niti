# 100 Chanakya Niti

A Flutter app that brings you **100 authentic Chanakya Niti teachings** in Hindi and Hinglish, each paired with a practical life lesson. The teachings are organised across **10 categories**, making it easy to explore wisdom on topics like wisdom, success, relationships, discipline, and self-growth.

---

## Features

- **100% offline reading** — every teaching is bundled with the app, so no internet connection is required.
- **Live search** — instantly filter teachings as you type.
- **Category filters** — browse teachings grouped into 10 themed categories.
- **Bookmarks & favorites** — save the teachings you want to revisit.
- **Adjustable font size** — tune the reading text to your comfort.
- **Reading progress tracker** — keep track of how far you have read.

---

## Download & Install

This app is distributed as **split APKs** to keep each download small. Pick the file that matches your device:

| APK | Best for |
| --- | --- |
| `app-arm64-v8a-release.apk` | **Modern Android phones** (most devices from the last several years) |
| `app-armeabi-v7a-release.apk` | **Older 32-bit Android phones** |
| `app-x86_64-release.apk` | **Emulators and x86 tablets** |

Download the correct APK from the [Releases](../../releases) page, then open it on your device to install. You may need to allow installation from unknown sources.

> If you are unsure which one to pick, `app-arm64-v8a-release.apk` is the right choice for almost all current phones.

---

## Build from Source

Make sure you have the Flutter SDK installed and Android tooling configured.

```bash
# 1. Fetch dependencies
flutter pub get

# 2. Build split release APKs
flutter build apk --release --split-per-abi
```

The generated APKs will be placed in:

```
build/app/outputs/flutter-apk/
```

---

## Built With

- [Flutter](https://flutter.dev/) — cross-platform UI toolkit
- [Dart](https://dart.dev/) — application language

---

## License

This project is provided for educational and personal reading purposes.
