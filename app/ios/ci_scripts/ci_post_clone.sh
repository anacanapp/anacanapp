#!/bin/sh
# Xcode Cloud: runs after the repository is cloned, before xcodebuild archives the Runner scheme.
# Mirrors the Codemagic ios-flutter-store preparation (docs/flutter/XCODE_CLOUD.md):
# Flutter 3.50.1 + Node 22, Dart defines and native config from the workflow's secret environment
# variables (the same anacan_native names as Codemagic), Generated.xcconfig, Swift package resolution.
# Prints variable names only, never values.
set -e

STEP="start"
trap 'code=$?; if [ "$code" -ne 0 ]; then echo "ci_post_clone.sh FAILED at step: $STEP (exit $code)"; fi' EXIT
step() { STEP="$1"; echo "== $1"; }

REPO="${CI_PRIMARY_REPOSITORY_PATH:?CI_PRIMARY_REPOSITORY_PATH is not set (not running on Xcode Cloud?)}"
FLUTTER_VERSION="3.50.1"

step "Flutter $FLUTTER_VERSION"
git clone https://github.com/flutter/flutter.git -b "$FLUTTER_VERSION" --depth 1 "$HOME/flutter"
export PATH="$HOME/flutter/bin:$PATH"
flutter --version 2>/dev/null | grep -q "^Flutter 3\.50\.1 " || { echo "Flutter $FLUTTER_VERSION expected"; exit 1; }
flutter precache --ios

step "Node 22"
HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 brew install node@22
export PATH="$(brew --prefix node@22)/bin:$PATH"
node --version

cd "$REPO"
step "flutter pub get"
(cd app && flutter pub get)

step "Environment defaults"
# Public, non-secret values (docs/CODEMAGIC.md, anacan_native table) are filled in when the workflow does not set
# them, so the workflow only needs the secrets. check_env.mjs still validates every value below.
: "${APP_VERSION:=60.0}"
: "${VITE_SUPABASE_URL:=https://api.anacan.az}"
: "${VITE_BACKEND_BOOTSTRAP:=source-first-v1}"
: "${VITE_AUTH_CUTOVER:=false}"
: "${VITE_AZURE_PARTNER_PAIRING:=true}"
: "${VITE_AZURE_GOOGLE_OAUTH_ENABLED:=true}"
: "${VITE_AZURE_APPLE_OAUTH_ENABLED:=true}"
: "${VITE_AZURE_REVENUECAT_ENABLED:=true}"
: "${VITE_ADMOB_IOS_APP_ID:=ca-app-pub-2615305918015147~8076918608}"
: "${VITE_CUSTOMERIO_ENVIRONMENT:=production}"
: "${VITE_CUSTOMERIO_REGION:=EU}"
: "${VITE_CUSTOMERIO_WORKSPACE_ID:=224149}"
: "${VITE_CUSTOMERIO_SOURCE_ID:=93570}"
# Customer.io stays off unless its write key is set (or the workflow sets VITE_CUSTOMERIO_ENABLED itself).
if [ -z "${VITE_CUSTOMERIO_ENABLED:-}" ]; then
  if [ -n "${VITE_CUSTOMERIO_CDP_WRITE_KEY:-}" ]; then VITE_CUSTOMERIO_ENABLED=true; else VITE_CUSTOMERIO_ENABLED=false; fi
fi
# The bundled admission must equal the live one (check_env compares them), so read it when it is not set.
if [ -z "${VITE_INITIAL_MANAGED_ADMISSION:-}" ]; then
  VITE_INITIAL_MANAGED_ADMISSION=$(curl -fsS https://api.anacan.az/.well-known/anacan-backend.json \
    | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>process.stdout.write(JSON.stringify(JSON.parse(s))))')
fi
export APP_VERSION VITE_SUPABASE_URL VITE_BACKEND_BOOTSTRAP VITE_AUTH_CUTOVER VITE_AZURE_PARTNER_PAIRING \
  VITE_AZURE_GOOGLE_OAUTH_ENABLED VITE_AZURE_APPLE_OAUTH_ENABLED VITE_AZURE_REVENUECAT_ENABLED VITE_ADMOB_IOS_APP_ID \
  VITE_CUSTOMERIO_ENABLED VITE_CUSTOMERIO_ENVIRONMENT VITE_CUSTOMERIO_REGION VITE_CUSTOMERIO_WORKSPACE_ID \
  VITE_CUSTOMERIO_SOURCE_ID VITE_INITIAL_MANAGED_ADMISSION
export FLUTTER_PLATFORM=ios

step "check_env (variable names and checks only, no values)"
DEFINES="$REPO/app/build/codemagic/dart_defines.json"
node app/tool/codemagic/check_env.mjs ios
step "Dart defines and native config"
node app/tool/codemagic/write_dart_defines.mjs "$DEFINES"
node app/tool/codemagic/apply_native_config.mjs ios

step "Xcode project structure"
# The committed project must already contain the extension targets, Runner Swift sources and
# spm_packages.json entries (Codemagic syncs them with app/tool/ios/add_extensions.rb).
node app/tool/ios/check_pbxproj.mjs

step "Allow Swift package resolution"
# Xcode Cloud disables automatic package resolution and expects a committed Package.resolved. None is committed:
# Flutter generates its plugin package (FlutterGeneratedPluginSwiftPackage) during the build, so the resolved file
# can only be produced here. `flutter build ios --config-only` already runs xcodebuild, so this must come first.
defaults write com.apple.dt.Xcode IDEPackageOnlyUseVersionsFromResolvedFile -bool NO
defaults write com.apple.dt.Xcode IDEDisableAutomaticPackageResolution -bool NO

step "Generated.xcconfig (version $APP_VERSION, build ${CI_BUILD_NUMBER:-1})"
# Xcode Cloud sets the final CFBundleVersion to its own build number (CI_BUILD_NUMBER) when it archives.
cd app
flutter build ios --release --config-only \
  --build-name="$APP_VERSION" \
  --build-number="${CI_BUILD_NUMBER:-1}" \
  --dart-define-from-file="$DEFINES"

step "Swift packages (Package.resolved for the Xcode Cloud archive)"
xcodebuild -resolvePackageDependencies -workspace ios/Runner.xcworkspace -scheme Runner
RESOLVED_WS=ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved
RESOLVED_PROJ=ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
if [ -f "$RESOLVED_WS" ] && [ ! -f "$RESOLVED_PROJ" ]; then mkdir -p "$(dirname "$RESOLVED_PROJ")"; cp "$RESOLVED_WS" "$RESOLVED_PROJ"; fi
if [ -f "$RESOLVED_PROJ" ] && [ ! -f "$RESOLVED_WS" ]; then mkdir -p "$(dirname "$RESOLVED_WS")"; cp "$RESOLVED_PROJ" "$RESOLVED_WS"; fi
[ -f "$RESOLVED_WS" ] || { echo "Package.resolved was not created at app/$RESOLVED_WS"; exit 1; }
echo "Package.resolved: $(grep -c '"identity"' "$RESOLVED_WS") packages"

step "Ready for Xcode Cloud archive"
