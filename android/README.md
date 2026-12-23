# Android toolchain

- Flutter 3.50 or newer on the stable channel, with Dart 3.14 or newer.
- Android SDK Platform 37.0, compile SDK 37, target SDK 37.
- Android Gradle Plugin 9.3.1, Gradle 9.5.0, JDK 17 or newer.
- AGP built-in Kotlin is enabled. Do not reapply `kotlin-android` to the app.
- Kotlin compiler 2.3.20 is selected with `apply false` in `settings.gradle.kts`
  to meet Flutter's supported Kotlin compiler version independently of AGP.
  The Kotlin Android plugin is not applied to the app.

This project retains the legacy Android Gradle DSL through
`android.newDsl=false` in `gradle.properties`. Remove it only after
all Android plugins have been verified with the new DSL. This flag is
independent of the built-in Kotlin setting.
See the [Flutter built-in Kotlin migration guide](https://docs.flutter.dev/release/breaking-changes/migrate-to-built-in-kotlin/for-app-developers).

Commit `pubspec.lock`: Android plugin versions must support built-in Kotlin.
In particular, `shared_preferences_android` requires version 2.4.24 or newer.

From the repository root on this Windows development environment:

```powershell
& 'C:/flutter/bin/flutter.bat' pub get
& 'C:/flutter/bin/flutter.bat' analyze --no-pub
& 'C:/flutter/bin/flutter.bat' test --no-pub
& 'C:/flutter/bin/flutter.bat' build apk --debug --flavor dev --no-pub
```

Build distribution APKs with an explicit build number:

```powershell
& 'C:/flutter/bin/flutter.bat' build apk --release --flavor prod --no-pub --split-per-abi --build-number=<N> --dart-define=APP_ENV=production
```

Android refuses to install an APK over one with a higher `versionCode`.
`pubspec.yaml` has no build number, so omitting `--build-number` uses 1.
`--split-per-abi` adds 2000 for arm64-v8a, the published APK. Version 1.4.0 used
build number 2002 (`versionCode` 4002), so use at least 2003 and increase it for
every release.
Build success does not verify Android 17 runtime behavior: check startup,
login and saved credentials, location permissions, attendance, seat requests,
log sharing, back navigation, and tablet/window resizing on a test device.

The current app uses public university endpoints rather than LAN device access,
so the API 37 local-network permission is not needed for these requests.
Review [Android 17 target behavior changes](https://developer.android.com/about/versions/17/behavior-changes-17)
when adding native functionality or new Android plugins.
