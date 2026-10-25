#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "Install Xcode and select it in Xcode > Settings > Locations > Command Line Tools."
  exit 1
fi
cache_dir=$(mktemp -d "${TMPDIR:-/tmp}/DuelRush-verify.XXXXXX")
report="$cache_dir/verification.txt"
exec > >(tee "$report") 2>&1
trap 'status=$?; if [ "$status" -eq 0 ]; then echo "PASS: Core tests and unsigned Debug/Release builds."; else echo "FAIL: validation stopped (exit $status)."; fi; echo "Report: $report"' EXIT
printf 'DuelRush verification: %s\n' "$(date -u '+%Y-%m-%d %H:%M:%S UTC')"
xcodebuild -version
xcodebuild -showsdks
swift test --scratch-path "$cache_dir/Core"
xcodebuild -resolvePackageDependencies -project DuelRush.xcodeproj -scheme DuelRush \
  -clonedSourcePackagesDirPath "$cache_dir/Packages"
xcodebuild -project DuelRush.xcodeproj -scheme DuelRush -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$cache_dir/DerivedData" \
  -clonedSourcePackagesDirPath "$cache_dir/Packages" CODE_SIGNING_ALLOWED=NO build
xcodebuild -project DuelRush.xcodeproj -scheme DuelRush -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$cache_dir/DerivedData" \
  -clonedSourcePackagesDirPath "$cache_dir/Packages" CODE_SIGNING_ALLOWED=NO build
