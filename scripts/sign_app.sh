#!/usr/bin/env bash
set -euo pipefail

app="${1:?Pass the path to Frost.app}"
previous="${2:-/Applications/Frost.app}"
# Self-signed local identities are not in the trusted-only (-v) list.
identity=$(security find-identity -p codesigning | awk '
    /Valid identities only/ {exit}
    /"Frost Local Signing"/ {print $2}')
if [[ ! "$identity" =~ ^[[:xdigit:]]{40}$ ]]; then
    echo 'Expected exactly one Frost Local Signing identity in the keychain. Refusing ad hoc signing.' >&2
    exit 1
fi

codesign --force --timestamp=none --sign "$identity" "$app"
codesign --verify --strict --deep -R "=identifier \"com.frost.app\" and certificate leaf = H\"$identity\"" "$app"

# An existing certificate-signed installation must recognize its replacement,
# and vice versa. Only the initial migration from ad hoc signing skips this.
if [[ -d "$previous" ]]; then
    codesign --verify --strict "$previous"
    if codesign -dvvv "$previous" 2>&1 | grep '^Signature=adhoc$' >/dev/null; then
        echo 'Migrating from ad hoc signing. macOS may require fresh authorization.'
    else
        requirement() {
            codesign -d -r- "$1" 2>&1 | sed -n 's/^designated => //p'
        }
        old_requirement=$(requirement "$previous")
        new_requirement=$(requirement "$app")
        [[ -n "$old_requirement" && -n "$new_requirement" ]]
        codesign --verify --strict -R "=$old_requirement" "$app"
        codesign --verify --strict -R "=$new_requirement" "$previous"
        echo 'Verified signing continuity with the previous build.'
    fi
fi
