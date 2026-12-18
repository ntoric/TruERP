# truerp_mobile

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## In-app updates and store builds

Builds distributed directly (APK download, enterprise) check the server for a
newer version at launch, when the app returns after 6 hours, and from
**Account → Check for updates**. If one is found they show a popup whose
**Download update** button opens the download link in the browser. Super
admins configure this in **Developer Settings → App Downloads → Mobile app
updates**. They can point it at a JSON manifest URL or use the newest
published release, and can set a minimum version. Below that version the
popup can't be dismissed.

Play Store and App Store builds must leave the updater out, because both
stores forbid apps that update themselves:

```sh
flutter build appbundle --release --dart-define=IN_APP_UPDATES=false
flutter build ipa       --release --dart-define=IN_APP_UPDATES=false
```

`IN_APP_UPDATES` is a compile-time constant, so with it set to `false` the update
check, popup and menu entry are removed from the build. The account sheet then
shows only the app version.
