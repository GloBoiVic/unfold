#!/bin/sh
# Fails if app code could send data off the device or use Apple's cloud model.
# Live Activities must update locally, so push tokens are refused too.
set -e
cd "$(dirname "$0")/.."
PATTERN='URLSession|NWConnection|import Network|import CloudKit|PrivateCloudCompute|cloudKitDatabase: \.(private|automatic)|requiresOnDeviceRecognition = false|pushType: \.token|pushTokenUpdates|pushToStartToken'
if grep -rnE "$PATTERN" Unfold UnfoldWidgets Shared UnfoldKit/Sources UnfoldKit/Tests ValidationHost; then
  echo "Privacy check FAILED: network or cloud API found above." >&2
  exit 1
fi
echo "Privacy check passed: no network or cloud APIs in app code."
