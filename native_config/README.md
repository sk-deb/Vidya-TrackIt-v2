# native_config

These files are **overlays** applied on top of a freshly generated Flutter
platform scaffold. We keep them here (instead of committing the whole `android/`
tree with its binary bits like the Gradle wrapper jar and launcher icons) so the
repo stays clean and the build is reproducible.

The CI workflow (`.github/workflows/build-apk.yml`) does:

```bash
flutter create . --platforms=android,ios --org com.vidya --project-name vidya_trackit
cp -rf native_config/android/* android/
```

Then builds. To build locally, run the same two commands once after cloning.

## What each overlay changes

- `android/app/src/main/AndroidManifest.xml` - adds location / foreground-service
  / notification permissions, declares the `flutter_background_service`
  foreground `location` service, and sets the default FCM channel.
- `android/app/build.gradle.kts` - enables core-library desugaring (needed by
  `flutter_local_notifications`), JVM 17, multidex, and the Google Services
  plugin for Firebase.

## iOS

For an iOS build, add to `ios/Runner/Info.plist`:

- `NSLocationWhenInUseUsageDescription`
- `NSLocationAlwaysAndWhenInUseUsageDescription`
- `UIBackgroundModes` -> `location`, `fetch`, `remote-notification`

and drop your `GoogleService-Info.plist` into `ios/Runner/`.
