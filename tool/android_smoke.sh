#!/usr/bin/env bash
# Installs the release APK, starts it and opens each tab.
set -euo pipefail
app=id.docnalar.docnalar
mkdir -p smoke
adb install DocNalar-Android.apk
adb logcat -c
adb shell monkey -p "$app" -c android.intent.category.LAUNCHER 1
sleep 20
adb exec-out screencap -p > smoke/1-start.png
size=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1)
w=${size%x*}; h=${size#*x}
adb shell input tap $((w / 2)) $((h * 93 / 100)); sleep 4
adb exec-out screencap -p > smoke/2-vault.png
adb shell input tap $((w * 5 / 6)) $((h * 93 / 100)); sleep 4
adb exec-out screencap -p > smoke/3-settings.png
adb logcat -d > smoke/logcat.txt
adb shell pidof "$app" || { echo "::error::The app is not running"; exit 1; }
if grep -E 'E/flutter|FATAL EXCEPTION|E flutter' smoke/logcat.txt; then
  echo "::error::Errors in the log"; exit 1
fi
