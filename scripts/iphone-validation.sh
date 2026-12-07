#!/bin/sh
# The combined iPhone validation session for #48 and #50, prepared, not run.
# It never signs, installs or talks to a phone, and never touches Unfold.
# See docs/research/iphone-validation.md for the whole procedure.
#
#   ./scripts/iphone-validation.sh preflight
#       Builds the validation host app and its tests (ValidationHost/) for a
#       generic iPhone without signing or installing anything, in its own
#       folder, and checks the products.
#   ./scripts/iphone-validation.sh check <derived-data-folder>
#       Refuses unless the only app and test bundle are the validation host's,
#       with their expected identifiers, and nothing mentions Unfold's bundle ID.
#   ./scripts/iphone-validation.sh collect <result.xcresult> <label> <device-id> <device-name>
#       Copies only the Markdown reports from a test run into
#       docs/research/iphone-validation/<label>/, after checking them.
set -e
start="$PWD"
cd "$(dirname "$0")/.."
UNFOLD_ID=io.github.globoivic.unfold
HOST_ID=io.github.globoivic.validationhost
TESTS_ID=io.github.globoivic.validationhost.tests
PREFLIGHT=/tmp/unfold-preflight-dd
PROJECT=ValidationHost/ValidationHost.xcodeproj/project.pbxproj

absolute() {
  case "$1" in
  /*) printf '%s\n' "$1" ;;
  *) printf '%s\n' "$start/$1" ;;
  esac
}

check() {
  products="$1/Build/Products"
  [ -d "$products" ] || { echo "No build products in $1." >&2; exit 1; }
  # The team is passed on the command line for a session only; one picked in
  # Xcode lands in the project file, where it must not be committed.
  status=0
  grep -n DEVELOPMENT_TEAM "$PROJECT" >&2 || status=$?
  case $status in
  1) ;;
  0) echo "Refusing: $PROJECT sets DEVELOPMENT_TEAM. Pass the team on the command line instead, and revert the project file." >&2; exit 1 ;;
  *) echo "Refusing: couldn't read $PROJECT." >&2; exit 1 ;;
  esac
  # grep exits 1 only when it read everything and found nothing; an error (2) refuses too.
  status=0
  grep -rlF "$UNFOLD_ID" "$products" >&2 || status=$?
  case $status in
  1) ;;
  0) echo "Refusing: the files above mention Unfold's bundle ID ($UNFOLD_ID)." >&2; exit 1 ;;
  *) echo "Refusing: couldn't search every file in $products." >&2; exit 1 ;;
  esac
  # Every app and test bundle, nested ones included, must be the host's.
  host=0; tests=0
  for bundle in $(find "$products" \( -name '*.xctest' -o -name '*.app' \) -type d); do
    plist="$bundle/Info.plist"
    [ -f "$plist" ] || { echo "Refusing: $bundle has no Info.plist." >&2; exit 1; }
    id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist" 2>/dev/null || echo "?")
    echo "  $(basename "$bundle"): $id"
    case "$(basename "$bundle"):$id" in
    "ValidationHost.app:$HOST_ID") host=$((host + 1)) ;;
    "ValidationHostTests.xctest:$TESTS_ID") tests=$((tests + 1)) ;;
    *) echo "Refusing: unexpected bundle or identifier." >&2; exit 1 ;;
    esac
  done
  [ "$host" = 1 ] && [ "$tests" = 1 ] || { echo "Refusing: expected one ValidationHost.app ($HOST_ID) and one ValidationHostTests.xctest ($TESTS_ID)." >&2; exit 1; }
  runs=0
  for run in "$products"/*.xctestrun; do
    [ -f "$run" ] || continue
    # Format 1 keys the test target by name; format 2 nests it in TestConfigurations.
    host_id=$(plutil -extract ValidationHostTests.TestHostBundleIdentifier raw -o - "$run" 2>/dev/null \
      || plutil -extract TestConfigurations.0.TestTargets.0.TestHostBundleIdentifier raw -o - "$run" 2>/dev/null \
      || echo "?")
    [ "$host_id" = "$HOST_ID" ] || { echo "Refusing: $(basename "$run") hosts the tests in $host_id, not $HOST_ID." >&2; exit 1; }
    echo "  $(basename "$run"): tests hosted by $host_id"
    runs=$((runs + 1))
  done
  [ "$runs" -ge 1 ] || { echo "No .xctestrun found." >&2; exit 1; }
  echo "No product mentions $UNFOLD_ID."
}

case "$1" in
preflight)
  xcodebuild build-for-testing \
    -project ValidationHost/ValidationHost.xcodeproj \
    -scheme ValidationHost \
    -destination 'generic/platform=iOS' \
    -derivedDataPath "$PREFLIGHT" \
    CODE_SIGNING_ALLOWED=NO -quiet
  echo "Built for a generic iPhone in $PREFLIGHT. Nothing was signed or installed."
  check "$PREFLIGHT"
  ;;
check)
  [ -n "$2" ] || { echo "Usage: $0 check <derived-data-folder>" >&2; exit 1; }
  check "$(absolute "$2")"
  ;;
collect)
  [ $# -eq 5 ] || { echo "Usage: $0 collect <result.xcresult> <label> <device-id> <device-name>" >&2; exit 1; }
  result=$(absolute "$2"); label="$3"; device_id="$4"; device_name="$5"
  [ -d "$result" ] || { echo "No result bundle at $result." >&2; exit 1; }
  case "$label" in
  *[!A-Za-z0-9_-]* | "") echo "The label may use only letters, digits, _ and -." >&2; exit 1 ;;
  esac
  [ ${#device_id} -ge 8 ] || { echo "Give the device identifier xcodebuild used." >&2; exit 1; }
  [ -n "$device_name" ] || { echo "Give the device's name as xcodebuild shows it." >&2; exit 1; }

  # Everything raw (console log, manifest with device name and identifier)
  # stays in a temporary folder outside the repository.
  raw=$(mktemp -d /tmp/unfold-validation-collect.XXXXXX)
  xcrun xcresulttool get log --path "$result" --type console > "$raw/console.txt" 2>&1 \
    || echo "No console log in this result; the reports are the attachments." >&2
  xcrun xcresulttool export attachments --path "$result" --output-path "$raw/attachments" > /dev/null
  manifest="$raw/attachments/manifest.json"
  [ -f "$manifest" ] || { echo "No attachments in $result." >&2; exit 1; }

  # Identifiers no copied file may contain: the ones given, the ones the
  # manifest records, and home-folder paths. A device named just "iPhone"
  # identifies nothing and would match every report, so it isn't checked.
  forbidden="$raw/forbidden"
  printf '%s\n' "$device_id" '/Users/' > "$forbidden"
  [ "$device_name" = "iPhone" ] || printf '%s\n' "$device_name" >> "$forbidden"
  staging="$raw/reports"
  mkdir "$staging"
  t=0
  while plutil -extract "$t" json -o /dev/null "$manifest" 2>/dev/null; do
    test_name=$(plutil -extract "$t.testIdentifier" raw -o - "$manifest" | tr -c 'A-Za-z0-9_-' '-' | sed 's/-*$//')
    a=0
    while plutil -extract "$t.attachments.$a" json -o /dev/null "$manifest" 2>/dev/null; do
      for key in deviceId deviceName; do
        value=$(plutil -extract "$t.attachments.$a.$key" raw -o - "$manifest" 2>/dev/null || true)
        [ -z "$value" ] || [ "$value" = "iPhone" ] || printf '%s\n' "$value" >> "$forbidden"
      done
      name=$(plutil -extract "$t.attachments.$a.suggestedHumanReadableName" raw -o - "$manifest")
      file=$(plutil -extract "$t.attachments.$a.exportedFileName" raw -o - "$manifest")
      case "$file" in
      "" | . | .. | */*) echo "Refusing: the manifest names an unexpected file ($file). Raw output is in $raw." >&2; exit 1 ;;
      esac
      case "$name" in
      capability-probe*.md | retrieval-report*.md)
        cp "$raw/attachments/$file" "$staging/$test_name-$a.md" ;;
      esac
      a=$((a + 1))
    done
    t=$((t + 1))
  done
  ls "$staging"/*.md > /dev/null 2>&1 || { echo "No reports found in $result. Raw output is in $raw." >&2; exit 1; }
  status=0
  grep -lF -f "$forbidden" "$staging"/*.md >&2 || status=$?
  case $status in
  1) ;;
  0) echo "Refusing: the reports above contain the device's name or identifier, or a /Users/ path. Nothing was copied. Raw output is in $raw." >&2; exit 1 ;;
  *) echo "Refusing: couldn't check every report. Nothing was copied. Raw output is in $raw." >&2; exit 1 ;;
  esac

  out="docs/research/iphone-validation/$label"
  rm -rf "$out"
  mkdir -p "$out"
  cp "$staging"/*.md "$out/"
  echo "Copied $(ls "$out" | wc -l | tr -d ' ') reports to $out (replacing any earlier copy)."
  echo "The console log and manifest stay in $raw, outside the repository."
  echo "Read the reports before committing: they should hold fictional data and measurements only."
  ;;
*)
  sed -n '2,14p' "$0"
  exit 1
  ;;
esac
