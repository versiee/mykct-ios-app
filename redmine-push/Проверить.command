#!/bin/zsh
set -e
cd "$(dirname "$0")"
for event in missing_result due_today due_soon; do
  xcrun simctl push booted anton1ks.college-ios-app "$event.apns"
  if [[ "$event" != due_soon ]]; then sleep 7; fi
done
