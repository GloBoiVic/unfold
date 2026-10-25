#!/bin/sh
# Runs the privacy check and the logic tests on this Mac.
# Set UNFOLD_SPEECH_TESTS=1 to also run Apple's speech model on fictional audio.
# Set UNFOLD_MODEL_EVAL=1 to also measure the on-device language model (about 10 minutes).
# Set UNFOLD_SUMMARY_EVAL=1 to also write summaries of the test journal with it (about a minute).
set -e
cd "$(dirname "$0")/.."
./scripts/check-privacy.sh
(cd UnfoldKit && swift test)
