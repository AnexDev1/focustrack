<p align="center"><img src="brand/graphics/out/featured/github-1280x640.png" alt="FocusTrack on a PC and a phone" width="900"></p>

# FocusTrack

See where your time goes, then block what takes it. For Windows and Android.

- **Screen time** for every app, by hour, day and month, on the PC and the phone
- **Blocker** for apps: always, after a daily limit, or during set hours. A friend can set the password, so you can't undo it alone
- **Live link** from phone to PC over your own network, encrypted, reconnecting by itself
- **Sleep, breaks and pick-ups** worked out from phone use, with no watch needed
- **Steps, heart rate and more** from Android's Health Connect
- **Private**: no account, no cloud, no server

## Run it

You need Flutter 3.47 or later. For Windows, also Visual Studio with *Desktop development with C++*; for Android, JDK 17.

```bash
flutter pub get
flutter run -d windows
flutter run -d <your phone>
```

After changing the database: `dart run build_runner build --delete-conflicting-outputs`

The Windows installer is made by `installer/build-installer.ps1`, see [its guide](installer/BUILD_WINDOWS_INSTALLER.md). Linux still builds, see [its guide](installer/BUILD_LINUX_INSTALLER.md), but the new features are only made for and tested on Windows and Android.

## Test it

```bash
flutter test
```

## What is where

| Folder | What |
| --- | --- |
| `lib/app` | Screens |
| `lib/design` | Colours, type, charts and illustrations. Rules in [DESIGN.md](DESIGN.md) |
| `lib/services` | Tracking, blocking, the phone link |
| `android/app/src/main/kotlin` | Background tracking, blocker, Health Connect, alerts |
| `windows/runner` | Tray, start with Windows, block guard |
| `landing` | The website: plain files, open `index.html` or upload the folder |
| `brand` | Logo, screenshots, graphics and the film. See [its guide](brand/README.md) |

## Limits worth knowing

The blocker is built for weak moments. A factory reset, safe mode or developer tools on a phone, or an administrator on a PC, can get past it. There is no way to reset a forgotten friend's password.

FocusTrack is not a medical tool.

## License

MIT, see [LICENSE](LICENSE).
