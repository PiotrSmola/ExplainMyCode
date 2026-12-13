#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -f pubspec.lock ]]; then
  flutter pub get --enforce-lockfile
else
  flutter pub get
fi
flutter gen-l10n
if grep -Eq '^  build_runner:' pubspec.yaml; then
  dart run build_runner build
fi
find lib test -type f -name '*.dart' ! -name '*.g.dart' ! -path 'lib/l10n/strings*.dart' \
  -exec dart format --output=none --set-exit-if-changed '{}' +
flutter analyze --no-pub
flutter test --no-pub --timeout 60s --reporter expanded
