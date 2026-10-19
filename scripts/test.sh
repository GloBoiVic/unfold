#!/bin/sh
# Runs the privacy check and the logic tests on this Mac.
# Set UNFOLD_SPEECH_TESTS=1 to also run Apple's speech model on fictional audio.
set -e
cd "$(dirname "$0")/.."
./scripts/check-privacy.sh
(cd UnfoldKit && swift test)
