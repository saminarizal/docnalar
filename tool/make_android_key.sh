#!/usr/bin/env bash
# Makes the Android release key on YOUR computer. On Windows, run it in Git Bash:
#   bash make_android_key.sh
# Keep docnalar-release.p12 and its password in a safe place: without them the app can never be updated.
set -euo pipefail
export MSYS_NO_PATHCONV=1
umask 077
[ ! -e docnalar-release.p12 ] || { echo "docnalar-release.p12 sudah ada. Berhenti agar kunci lama tidak tertimpa."; exit 1; }
read -rsp "Buat kata sandi (minimal 12 karakter): " PASS; echo
read -rsp "Ulangi kata sandi: " AGAIN; echo
[ "$PASS" = "$AGAIN" ] || { echo "Kata sandi tidak sama."; exit 1; }
[ ${#PASS} -ge 12 ] || { echo "Kata sandi terlalu pendek."; exit 1; }
export PASS
# Relative names only: with path conversion off, Git for Windows' openssl cannot find /tmp.
key=.docnalar-key.tmp cert=.docnalar-cert.tmp log=.docnalar-log.tmp
trap 'rm -f "$key" "$cert" "$log"' EXIT
fail() { echo "GAGAL membuat kunci. Pesan openssl:"; cat "$log"; rm -f docnalar-release.p12 docnalar-release.base64.txt; exit 1; }
echo "Membuat kunci, tunggu sebentar..."
openssl req -x509 -newkey rsa:4096 -sha256 -days 10950 -subj "/CN=DocNalar" \
  -keyout "$key" -out "$cert" -passout env:PASS 2>"$log" || fail
openssl pkcs12 -export -name docnalar -inkey "$key" -in "$cert" \
  -passin env:PASS -passout env:PASS -out docnalar-release.p12 2>"$log" || fail
openssl base64 -A -in docnalar-release.p12 -out docnalar-release.base64.txt 2>"$log" || fail
cat <<'T'
Selesai. Di GitHub: Settings > Secrets and variables > Actions, tambahkan dua secret:
  ANDROID_KEYSTORE_BASE64    isi berkas docnalar-release.base64.txt
  ANDROID_KEYSTORE_PASSWORD  kata sandi yang baru dibuat
Lalu hapus docnalar-release.base64.txt dan simpan docnalar-release.p12 di tempat aman.
T
