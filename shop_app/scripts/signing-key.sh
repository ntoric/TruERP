#!/bin/bash
# Sets up and checks the key that signs TruERP Shop releases. Run through make.
# Passwords go to keytool through the environment, never its command line.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."

PROPS=android/key.properties
DEFAULT_STORE="$HOME/.truerp/truerp-shop-release.jks"

die() { echo "Error: $*" >&2; exit 1; }
# keytool in English whatever the computer's language, so its output can be read.
kt() { keytool -J-Duser.language=en -J-Duser.country=US "$@"; }
prop() { sed -n "s/^$1=//p" "$PROPS" | head -1; }

load() {
  [ -f "$PROPS" ] || die "no signing key is set. Run: make signing-key"
  STORE=$(prop storeFile); ALIAS=$(prop keyAlias); STORE_PASS=$(prop storePassword)
  export STORE_PASS
  [ -f "$STORE" ] || die "the keystore $STORE is missing. Restore it from your backup."
}

list_key() { # store alias
  kt -list -v -keystore "$1" -alias "$2" -storepass:env STORE_PASS 2>/dev/null
}
sha256() { sed -n 's/^.*SHA256: *//p' | head -1; }

check() {
  load
  list_key "$STORE" "$ALIAS" >/dev/null || die "can't open $STORE with the saved password and alias."
}

write_props() { # store alias storepass keypass
  local tmp
  tmp=$(mktemp "$PROPS.XXXXXX")
  printf 'storeFile=%s\nkeyAlias=%s\nstorePassword=%s\nkeyPassword=%s\n' "$@" >"$tmp"
  mv "$tmp" "$PROPS"
}

# Characters a .properties file would read differently.
plain() { case $1 in *\\*|' '*) die "$2 can't contain a backslash or start with a space." ;; esac; }

use_existing() {
  local store alias key_pass aliases
  [ -f "$KEYSTORE" ] || die "$KEYSTORE doesn't exist."
  store="$(cd "$(dirname "$KEYSTORE")" && pwd)/$(basename "$KEYSTORE")"
  read -r -s -p "Keystore password: " STORE_PASS; echo
  export STORE_PASS
  aliases=$(kt -list -v -keystore "$store" -storepass:env STORE_PASS 2>/dev/null |
    awk '/^Alias name: /{a=substr($0,13)} /^Entry type: PrivateKeyEntry/{print a}') || true
  [ -n "$aliases" ] || die "wrong password, or no private key in that keystore."
  alias=${KEY_ALIAS:-$aliases}
  case $alias in *$'\n'*) die "it holds several keys. Add KEY_ALIAS=name, one of: $(echo $aliases)" ;; esac
  list_key "$store" "$alias" >/dev/null || die "no key named $alias. It holds: $(echo $aliases)"
  read -r -s -p "Key password (Enter if the same): " key_pass; echo
  key_pass=${key_pass:-$STORE_PASS}
  plain "$STORE_PASS" "The password"; plain "$key_pass" "The password"; plain "$store" "The path"
  write_props "$store" "$alias" "$STORE_PASS" "$key_pass"
}

create() {
  local store=$DEFAULT_STORE alias=${KEY_ALIAS:-truerp-shop}
  if [ -e "$store" ]; then
    die "$store already exists and won't be replaced. To use it: make signing-key KEYSTORE=$store"
  fi
  plain "$store" "The path"
  mkdir -p "$(dirname "$store")"
  STORE_PASS=$(openssl rand -hex 24); export STORE_PASS
  # PKCS12 uses one password for the store and the key.
  keytool -genkeypair -keystore "$store" -storetype PKCS12 -alias "$alias" \
    -keyalg RSA -keysize 4096 -validity 10950 -dname "CN=TruERP Shop, O=TruERP, C=IN" \
    -storepass:env STORE_PASS >/dev/null 2>&1 || { rm -f "$store"; die "keytool couldn't create the key."; }
  write_props "$store" "$alias" "$STORE_PASS" "$STORE_PASS"
}

info() {
  check
  echo "Keystore:  $STORE"
  echo "Alias:     $ALIAS"
  echo "SHA-256:   $(list_key "$STORE" "$ALIAS" | sha256)"
}

# Confirms the built APK really carries the configured key.
verify() {
  check
  local sdk tool want got
  sdk=${ANDROID_HOME:-$(sed -n 's/^sdk.dir=//p' android/local.properties 2>/dev/null)}
  tool=$(ls -d "${sdk:-none}"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1 || true)
  [ -n "$tool" ] || die "apksigner not found in the Android SDK, so the APK's signature wasn't checked."
  want=$(list_key "$STORE" "$ALIAS" | sha256 | tr -d ': ' | tr 'A-F' 'a-f')
  got=$("$tool" verify --print-certs "$1" | sed -n 's/^.*certificate SHA-256 digest: //p' | head -1)
  [ -n "$want" ] && [ "$want" = "$got" ] || die "$1 isn't signed with the release key."
  echo "Signed with the release key: $1"
}

case ${1:-} in
  set)
    command -v keytool >/dev/null || die "keytool not found. Install a JDK."
    if [ -e "$PROPS" ]; then
      die "a signing key is already set (see: make signing-info). Changing it stops installed apps from updating. To replace it anyway, first move $PROPS somewhere safe."
    fi
    if [ -n "${KEYSTORE:-}" ]; then use_existing; else create; fi
    echo "Signing key set."
    info
    cat <<MSG

Back up BOTH of these now, somewhere private. Without them you can never
update the installed app again:
  $STORE
  $PWD/$PROPS  (holds the password)

Next: make apk
MSG
    ;;
  info) info ;;
  check) check ;;
  verify) verify "$2" ;;
  *) die "run this through make: make signing-key" ;;
esac
