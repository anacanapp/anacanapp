#!/bin/sh
# Xcode Cloud: runs after the repository is cloned, before xcodebuild archives the Runner scheme.
# Mirrors the Codemagic ios-flutter-store preparation (docs/flutter/XCODE_CLOUD.md):
# Flutter 3.50.1 + Node 22, Dart defines and native config from the workflow's secret environment
# variables (the same anacan_native names as Codemagic), Generated.xcconfig, Swift package resolution.
# Prints variable names only, never values.
set -e

REPO="${CI_PRIMARY_REPOSITORY_PATH:?CI_PRIMARY_REPOSITORY_PATH is not set (not running on Xcode Cloud?)}"
FLUTTER_VERSION="3.50.1"

echo "== Flutter $FLUTTER_VERSION"
git clone https://github.com/flutter/flutter.git -b "$FLUTTER_VERSION" --depth 1 "$HOME/flutter"
export PATH="$HOME/flutter/bin:$PATH"
flutter --version 2>/dev/null | grep -q "^Flutter 3\.50\.1 " || { echo "Flutter $FLUTTER_VERSION expected"; exit 1; }
flutter precache --ios

echo "== Node 22"
HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 brew install node@22
export PATH="$(brew --prefix node@22)/bin:$PATH"
node --version

cd "$REPO"
echo "== flutter pub get"
(cd app && flutter pub get)

echo "== Environment, Dart defines, native config"
export APP_VERSION="${APP_VERSION:-60.0}"
export FLUTTER_PLATFORM=ios
DEFINES="$REPO/app/build/codemagic/dart_defines.json"
node app/tool/codemagic/check_env.mjs ios
node app/tool/codemagic/write_dart_defines.mjs "$DEFINES"
node app/tool/codemagic/apply_native_config.mjs ios

echo "== Xcode project structure"
# The committed project must already contain the extension targets, Runner Swift sources and
# spm_packages.json entries (Codemagic syncs them with app/tool/ios/add_extensions.rb).
node app/tool/ios/check_pbxproj.mjs

echo "== Generated.xcconfig (version $APP_VERSION, build ${CI_BUILD_NUMBER:-1})"
# Xcode Cloud sets the final CFBundleVersion to its own build number (CI_BUILD_NUMBER) when it archives.
cd app
flutter build ios --release --config-only \
  --build-name="$APP_VERSION" \
  --build-number="${CI_BUILD_NUMBER:-1}" \
  --dart-define-from-file="$DEFINES"

echo "== Swift packages"
# Xcode Cloud disables automatic package resolution and expects a Package.resolved; none is committed,
# because Flutter generates its plugin package during the build. Resolve once here so the file exists.
defaults write com.apple.dt.Xcode IDEPackageOnlyUseVersionsFromResolvedFile -bool NO
defaults write com.apple.dt.Xcode IDEDisableAutomaticPackageResolution -bool NO
xcodebuild -resolvePackageDependencies -workspace ios/Runner.xcworkspace -scheme Runner

echo "== Ready for Xcode Cloud archive"
