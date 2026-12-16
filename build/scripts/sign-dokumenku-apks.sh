#!/usr/bin/env bash
# Sign only the APKs delivered to users. The build and native engine are unchanged.
set -euo pipefail
umask 077
mode=${1:-}
if [[ "$mode" != --check && "$mode" != --sign ]]; then
  echo 'Usage: sign-dokumenku-apks.sh --check|--sign' >&2; exit 2
fi
if [[ -z "${DOKUMENKU_SIGNING_BUNDLE:-}" ]]; then
  echo '::error::Missing repository Actions secret DOKUMENKU_SIGNING_BUNDLE. Configure the permanent signing key before building.' >&2
  exit 1
fi
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
# Decode without exposing the bundle, key, or password to command arguments/logs.
python3 - "$temp" <<'PY'
import base64, json, os, pathlib, sys
directory = pathlib.Path(sys.argv[1])
try:
    bundle = json.loads(os.environ['DOKUMENKU_SIGNING_BUNDLE'])
    password = bundle['password']
    if not isinstance(password, str) or len(password) < 24 or '\n' in password or '\r' in password:
        raise ValueError('invalid password')
    key = base64.b64decode(bundle['keystore'], validate=True)
    if not key:
        raise ValueError('empty keystore')
    (directory / 'key.p12').write_bytes(key)
    # apksigner consumes one password line per password source. Separate files
    # prevent EOF when the store and private key share the same password.
    (directory / 'password').write_text(password + '\n', encoding='utf-8')
    (directory / 'key-password').write_text(password + '\n', encoding='utf-8')
except (KeyError, ValueError, TypeError, OSError):
    print('::error::Invalid DokumenKu signing bundle. Use the original private backup.', file=sys.stderr)
    sys.exit(1)
PY
unset DOKUMENKU_SIGNING_BUNDLE

# Derive the public certificate fingerprint from the actual key, not the filename.
keytool -exportcert -storetype PKCS12 -keystore "$temp/key.p12" \
  -storepass:file "$temp/password" -alias dokumenku > "$temp/cert.der"
expected=$(sha256sum "$temp/cert.der" | cut -d' ' -f1)
# Pin the public certificate identity to prevent accidental key rotation.
# The SHA-256 digest is public; no key or password belongs in source control.
if [[ "$expected" != "00aafc486285a2fdd3f938d99f17875aaad18ddb30e6432daf05cd53a9a094e4" ]]; then
  echo '::error::Signing certificate does not match the original DokumenKu permanent key. Restore the original signing bundle.' >&2
  exit 1
fi
echo "DokumenKu signing certificate SHA-256: $expected"
if [[ "$mode" == --check ]]; then exit 0; fi

sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
[[ -n "$sdk" && -d "$sdk/build-tools" ]] || { echo '::error::Android SDK build-tools not found.' >&2; exit 1; }
apksigner=$(find "$sdk/build-tools" -name apksigner -type f | sort -V | tail -n 1)
[[ -x "$apksigner" ]] || { echo '::error::apksigner not found.' >&2; exit 1; }
shopt -s nullglob
arm=(build/out/*arm64-v8a*.apk)
x86=(build/out/*x86_64*.apk)
(( ${#arm[@]} > 0 && ${#x86[@]} > 0 )) || { echo '::error::Expected both ARM64 and x86_64 APKs.' >&2; exit 1; }
for apk in "${arm[@]}" "${x86[@]}"; do
  # apksigner replaces the temporary Gradle debug signature with the permanent one.
  "$apksigner" sign --ks "$temp/key.p12" --ks-type PKCS12 --ks-key-alias dokumenku \
    --ks-pass "file:$temp/password" --key-pass "file:$temp/key-password" \
    --v4-signing-enabled false --out "$temp/signed.apk" "$apk"
  verification=$("$apksigner" verify --verbose --print-certs "$temp/signed.apk")
  actual=$(printf '%s\n' "$verification" | awk -F ': ' '/^Signer #[0-9]+ certificate SHA-256 digest:/ {print tolower($2)}')
  if [[ "$actual" != "$expected" ]]; then
    echo "::error::Certificate verification failed for $(basename "$apk")" >&2; exit 1
  fi
  mv -- "$temp/signed.apk" "$apk"
  echo "Verified permanent APK signature: $(basename "$apk")"
done
