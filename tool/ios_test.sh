#!/bin/bash
# Runs the integration test in the iPhone simulator given as $1.
#
# Now and then the app starts and draws, but the test tool never connects to
# it. A try that gets no answer is stopped and repeated. A test that answers
# and fails is not repeated.
set -u
device="$1"
log="$(mktemp)"
for try in 1 2 3; do
  # The first try includes the Xcode build.
  limit=$([ "$try" = 1 ] && echo 720 || echo 300)
  : > "$log"
  flutter test integration_test -d "$device" > >(tee "$log") 2>&1 &
  pid=$!
  waited=0
  while kill -0 "$pid" 2>/dev/null && [ "$waited" -lt "$limit" ]; do
    sleep 5
    waited=$((waited + 5))
  done
  if ! kill -0 "$pid" 2>/dev/null; then
    wait "$pid"
    exit $?
  fi
  echo "::warning::Try $try: no answer from the app after ${limit}s."
  echo "== What the app itself logged"
  xcrun simctl spawn "$device" log show --last 6m --style compact \
    --predicate 'process == "Runner" AND (sender == "Flutter" OR messageType == fault)' | tail -40 | cut -c1-300
  xcrun simctl listapps "$device" | grep -c id.docnalar.docnalar || true
  pkill -P "$pid" 2>/dev/null
  kill "$pid" 2>/dev/null
  pkill -f "flutter_tools.snapshot" 2>/dev/null
  xcrun simctl terminate "$device" id.docnalar.docnalar 2>/dev/null
  xcrun simctl uninstall "$device" id.docnalar.docnalar 2>/dev/null
  sleep 5
done
echo "::error::The test tool could not connect to the app in three tries."
exit 1
