#!/bin/sh
# The combined iPhone validation session for #48 and #50, prepared, not run.
# It never installs, replaces or touches the Unfold app or its journal.
# See docs/research/iphone-validation.md for the whole procedure.
#
#   ./scripts/iphone-validation.sh preflight
#       Builds the UnfoldKit tests for a generic iPhone without signing or
#       installing anything, and prints what would be installed.
#   ./scripts/iphone-validation.sh collect <result.xcresult> <label>
#       Copies the reports from a test run into docs/research/iphone-validation/.
set -e
cd "$(dirname "$0")/.."
UNFOLD_ID=io.github.globoivic.unfold
DERIVED=/tmp/unfold-validation-dd

case "$1" in
preflight)
  (cd UnfoldKit && xcodebuild build-for-testing \
    -scheme UnfoldKit \
    -destination 'generic/platform=iOS' \
    -derivedDataPath "$DERIVED" \
    CODE_SIGNING_ALLOWED=NO -quiet)
  echo "Built for a generic iPhone. Nothing was signed or installed."
  found=0
  for bundle in $(find "$DERIVED/Build/Products" -maxdepth 3 \( -name '*.xctest' -o -name '*.app' \) -not -path '*/PlugIns/*'); do
    plist="$bundle/Info.plist"
    [ -f "$plist" ] || continue
    id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist" 2>/dev/null || echo "?")
    echo "  $(basename "$bundle"): $id"
    if [ "$id" = "$UNFOLD_ID" ]; then
      echo "Refusing: a test product uses Unfold's bundle ID." >&2
      exit 1
    fi
    found=1
  done
  [ "$found" = 1 ] || { echo "No test products found." >&2; exit 1; }
  ;;
collect)
  result="$2"; label="$3"
  [ -d "$result" ] && [ -n "$label" ] || { echo "Usage: $0 collect <result.xcresult> <label>" >&2; exit 1; }
  out="docs/research/iphone-validation/$label"
  mkdir -p "$out"
  xcrun xcresulttool get log --path "$result" --type console > "$out/console.txt"
  xcrun xcresulttool export attachments --path "$result" --output-path "$out/attachments" > /dev/null
  echo "Saved to $out. Read it before committing: it should hold fictional data and measurements only."
  ;;
*)
  sed -n '2,13p' "$0"
  exit 1
  ;;
esac
