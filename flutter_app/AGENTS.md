# Flutter migration workspace

This directory is the active Flutter Android application. It supersedes the
parent documents' Godot target for work inside `flutter_app/`. The source
baseline is `master` at `a2c7a05` (2.108), not `v3.0`. Read README.md and
MIGRATION.md before changing an integration.

- Keep app ID `com.appsimple.DetectorBilleteFalso2`, product `remove_ads`,
  advertising placements and the pre-v3 daily third-review policy.
- Preserve all 62 locales and official catalog content. The parent banknote
  checklist applies before changing banknotes; the pinned import tool is for
  reproducing the original baseline, not adding content.
- Run `flutter analyze`, `flutter test` and an Android debug build after
  material changes. Emulator tests use `-no-window`; never overwrite an
  existing device installation or erase user data to work around signing.
- Keep Firebase config, `.codex/`, the local Codex BAT, signing properties,
  keystores and build outputs out of Git.
- Prefer small patches, typed Dart and platform services with failure paths
  that preserve offline access. Do not reintroduce Godot runtime dependencies.
- Do not add the later AR/tracker/capture flow to this pre-v3 migration unless
  explicitly requested.
