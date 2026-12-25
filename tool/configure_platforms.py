"""Applies DocNalar's settings to the platform folders made by `flutter create`.

Safe to run more than once. Fails if the templates no longer match.
"""
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")


def sub(text, pattern, replacement, what):
    out, n = re.subn(pattern, replacement, text, count=1)
    if n != 1:
        sys.exit(f"configure_platforms: cannot set {what}")
    return out


manifest = root / "android/app/src/main/AndroidManifest.xml"
text = manifest.read_text(encoding="utf-8")
if "android:allowBackup" not in text:
    text = sub(text, r'android:label="[^"]*"',
               'android:label="DocNalar"\n        android:allowBackup="false"',
               "application label")
if "tools:node" not in text:
    # A plugin must not bring network access into the release build.
    text = sub(text, r"<manifest ([^>]*)>",
               r'<manifest \1 xmlns:tools="http://schemas.android.com/tools">'
               '\n    <uses-permission android:name="android.permission.INTERNET" tools:node="remove"/>',
               "INTERNET removal")
manifest.write_text(text, encoding="utf-8")

main_cpp = root / "windows/runner/main.cpp"
text = main_cpp.read_text(encoding="utf-8")
if 'L"DocNalar"' not in text:
    text = sub(text, r'L"docnalar"', 'L"DocNalar"', "window title")
    main_cpp.write_text(text, encoding="utf-8")
print("Platform settings applied.")
