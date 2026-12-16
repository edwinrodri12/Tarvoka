#!/usr/bin/env bash
# Build a disposable, locally signed QA APK. Never opens a release keystore.
set -euo pipefail
umask 077
if [[ $# != 4 || ! $1 =~ ^(debug|release)$ ]]; then
    echo "Usage: $0 debug|release stock.apk native.zip new-output-directory" >&2
    exit 2
fi
mode=$1
source_apk=$2
native=$3
out=$4
tools=$(cd "$(dirname "$0")" && pwd)
for cmd in keytool apksigner zipalign python3 openssl; do command -v "$cmd" >/dev/null; done
mkdir -- "$out"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
unsigned="$work/unsigned.apk"
signed="$work/$mode-16k-lab.apk"
python3 "$tools/prepare_android_16k_apk.py" "$mode" "$source_apk" "$unsigned" \
    --prepare-from "$native" > "$out/prepared.json"
zipalign -c 4 "$unsigned"
LAB_PASSWORD=$(openssl rand -hex 24)
export LAB_PASSWORD
keytool -genkeypair -keystore "$work/lab.p12" -storetype PKCS12 -alias lab \
    -storepass:env LAB_PASSWORD -keyalg RSA -keysize 2048 -validity 30 -dname 'CN=TARVOKA QA'
apksigner sign --ks "$work/lab.p12" --ks-pass env:LAB_PASSWORD --ks-key-alias lab \
    --v4-signing-enabled false --out "$signed" "$unsigned"
apksigner verify --verbose --print-certs "$signed" > "$out/cert.log"
expected=$(keytool -exportcert -alias lab -keystore "$work/lab.p12" -storepass:env LAB_PASSWORD | openssl dgst -sha256 -r | cut -d' ' -f1)
test "$(awk '/Signer #1 certificate SHA-256 digest:/{print $NF}' "$out/cert.log")" = "$expected"
zipalign -c 4 "$signed"
python3 "$tools/prepare_android_16k_apk.py" "$mode" "$source_apk" "$signed" > "$out/final.json"
python3 "$tools/verify_android_native_elf.py" "$signed" --require-16k > "$out/elf.log"
python3 "$tools/audit_android_studio_boundary.py" "$signed" --apk --require-m04-motion \
    --project "$tools/.." > "$out/audit.log"
mv -- "$signed" "$out/"
cat "$out/final.json"
