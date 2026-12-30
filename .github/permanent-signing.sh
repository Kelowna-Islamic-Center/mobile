#!/bin/bash
# Prepares signing with the permanent key from the repository's secrets, for both apps.
# Without the secrets it only says permanent=false, and the build uses its test key.
# Usage: SIGNING_KEYSTORE_BASE64=... SIGNING_PASSWORD=... permanent-signing.sh path/to/key.properties
set -euo pipefail
export LC_ALL=C
umask 077

ALIAS=kelowna-test

stop() {
  echo "::error title=Signing key::$1 See \"Permanent key\" in wear/README.md."
  exit 1
}

# Pasting a secret can add a line end
password="${SIGNING_PASSWORD:-}"
password="${password//[$'\r\n']/}"
keystore="${SIGNING_KEYSTORE_BASE64:-}"
keystore="${keystore//[[:space:]]/}"

if [ -z "$password" ] && [ -z "$keystore" ]; then
  echo "No permanent key in the repository's secrets. This build uses the test key."
  echo "permanent=false" >> "$GITHUB_OUTPUT"
  exit 0
fi
[ -n "$keystore" ] || stop "The secret SIGNING_KEYSTORE_BASE64 is missing, but SIGNING_PASSWORD is there."
[ -n "$password" ] || stop "The secret SIGNING_PASSWORD is missing, but SIGNING_KEYSTORE_BASE64 is there."
[[ "$password" != *[![:graph:]]* ]] || stop "SIGNING_PASSWORD may only have English letters, digits and signs, without spaces."

# Outside the folders that are cached or uploaded
file="$RUNNER_TEMP/permanent-signing.p12"
base64 -d <<< "$keystore" > "$file" 2> /dev/null || stop "SIGNING_KEYSTORE_BASE64 isn't complete base64 text. Copy the whole file again."

# A request for a certificate needs the password, the alias and the private key, so it tests all of them
export SIGNING_PASSWORD="$password"
if ! answer="$(keytool -J-Duser.language=en -certreq -keystore "$file" -storetype PKCS12 -storepass:env SIGNING_PASSWORD -alias "$ALIAS" 2>&1)"; then
  case "$answer" in
    *"password was incorrect"*) stop "SIGNING_PASSWORD is not the password of the key in SIGNING_KEYSTORE_BASE64." ;;
    *"does not exist"* | *"has no"*) stop "The key in SIGNING_KEYSTORE_BASE64 doesn't have the name (alias) $ALIAS." ;;
    *) stop "SIGNING_KEYSTORE_BASE64 can't be read as a PKCS12 key file. Copy the whole file again." ;;
  esac
fi

# In this format a backslash is written twice
escaped="${password//\\/\\\\}"
printf 'storeFile=%s\nstorePassword=%s\nkeyAlias=%s\nkeyPassword=%s\n' "$file" "$escaped" "$ALIAS" "$escaped" > "$1"
echo "This build uses the permanent key."
echo "permanent=true" >> "$GITHUB_OUTPUT"
