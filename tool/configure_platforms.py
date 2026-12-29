"""Applies DocNalar's settings to the platform folders made by `flutter create`.

Safe to run more than once. Fails if the templates no longer match.
"""
import pathlib
import plistlib
import re
import shutil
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

gradle = root / "android/app/build.gradle.kts"
text = gradle.read_text(encoding="utf-8")
if "ANDROID_KEYSTORE" not in text:
    # CI passes the release key through the environment; without it the debug key is used.
    text = sub(text, r"\n    buildTypes \{", """
    signingConfigs {
        System.getenv("ANDROID_KEYSTORE")?.let { path ->
            create("release") {
                storeFile = file(path)
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = "docnalar"
                keyPassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
            }
        }
    }

    buildTypes {""", "signing configuration")
    text = sub(text, r'signingConfig = signingConfigs\.getByName\("debug"\)',
               'signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")',
               "release signing")
    gradle.write_text(text, encoding="utf-8")

plist = root / "ios/Runner/Info.plist"
with plist.open("rb") as f:
    info = plistlib.load(f)
info.update({
    "CFBundleDisplayName": "DocNalar",
    "CFBundleDevelopmentRegion": "id",
    "CFBundleLocalizations": ["id", "en"],
    "NSCameraUsageDescription": "Kamera dipakai untuk memotret dokumen yang ingin Anda lindungi.",
    "NSPhotoLibraryUsageDescription": "Galeri dibuka saat Anda memilih foto dokumen.",
})
with plist.open("wb") as f:
    plistlib.dump(info, f)

# pdfrx needs iOS 15.
project = root / "ios/Runner.xcodeproj/project.pbxproj"
text = project.read_text(encoding="utf-8")
text, n = re.subn(r"IPHONEOS_DEPLOYMENT_TARGET = [\d.]+;", "IPHONEOS_DEPLOYMENT_TARGET = 15.0;", text)
if n == 0:
    sys.exit("configure_platforms: cannot set the iOS version")
project.write_text(text, encoding="utf-8")

# Icons are rendered once from website/src/assets/mark.svg and copied over the template's.
icons = pathlib.Path(__file__).resolve().parent / "icons"
for source in icons.rglob("*"):
    if source.is_file():
        target = root / source.relative_to(icons)
        if not target.parent.is_dir():
            sys.exit(f"configure_platforms: missing {target.parent}")
        shutil.copyfile(source, target)

main_cpp = root / "windows/runner/main.cpp"
text = main_cpp.read_text(encoding="utf-8")
if 'L"DocNalar"' not in text:
    text = sub(text, r"size\(1280, 720\)", "size(1360, 860)", "window size")
    text = sub(text, r'L"docnalar"', 'L"DocNalar"', "window title")
    main_cpp.write_text(text, encoding="utf-8")
print("Platform settings applied.")
