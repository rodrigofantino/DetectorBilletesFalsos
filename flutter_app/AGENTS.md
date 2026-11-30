# Flutter workspace

This directory is the active Flutter application with Android, iOS, and web
targets. The migration baseline is `master` at `a2c7a05` (2.108). Read
`README.md` and `MIGRATION.md` before changing an integration.

## VS Code on macOS

- Open `flutter_app/` in VS Code so it loads the workspace's Flutter and Dart
  extension recommendations and launch configurations.
- Use the integrated terminal with `zsh`. Compare `flutter --version` with the
  SDK versions documented in `README.md` and use `flutter doctor -v` to diagnose
  machine setup. Keep SDK paths in local settings.
- Use **Android · debug** with an Android device or emulator, **iOS · debug**
  with a selected iPhone or iOS Simulator, and **Web · UI preview** for browser
  checks. See `README.md` for iOS signing and export.

## Implementation and verification

- Keep app ID `com.appsimple.DetectorBilleteFalso2`, product `remove_ads`,
  advertising placements and the pre-v3 daily third-review policy.
- Preserve all 62 locales and official catalog content. The parent banknote
  checklist applies before changing banknotes; the pinned import tool is for
  reproducing the original baseline, not adding content.
- Run `flutter analyze`, `flutter test` and an Android debug build after
  material changes. Start with `flutter pub get` on a fresh checkout and review
  any changes to `pubspec.lock` before committing. Emulator tests use
  `-no-window`. Never overwrite an existing device installation or erase user
  data to work around signing.
- Keep Firebase config, `.codex/`, the local Codex BAT, signing properties,
  keystores and build outputs out of Git.
- Prefer small patches, typed Dart and platform services with failure paths
  that preserve offline access. Do not reintroduce Godot runtime dependencies.
- Do not add the later AR/tracker/capture flow to this pre-v3 migration unless
  explicitly requested.
