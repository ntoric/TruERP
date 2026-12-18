#!/bin/bash
# Shows or raises the app version in pubspec.yaml. Run through make.
set -euo pipefail
cd "$(dirname "$0")/.."

die() { echo "Error: $*" >&2; exit 1; }

line=$(grep -E '^version:' pubspec.yaml) || die "pubspec.yaml has no version."
re='^version: *([0-9]+)\.([0-9]+)\.([0-9]+)\+([0-9]+)[[:space:]]*$'
[[ $line =~ $re ]] || die "can't read \"$line\" in pubspec.yaml. Expected version: 1.2.3+4"
major=${BASH_REMATCH[1]} minor=${BASH_REMATCH[2]} patch=${BASH_REMATCH[3]} build=${BASH_REMATCH[4]}
old=$major.$minor.$patch

case ${1:-} in
  show) echo "$old (build $build)" ;;
  bump)
    if [ -n "${VERSION:-}" ]; then
      [ -z "${PART:-}" ] || die "use PART or VERSION, not both."
      num='(0|[1-9][0-9]{0,5})'
      [[ $VERSION =~ ^$num\.$num\.$num$ ]] || die "VERSION must look like 1.5.0"
      a=${BASH_REMATCH[1]} b=${BASH_REMATCH[2]} c=${BASH_REMATCH[3]}
      (( a > major || (a == major && (b > minor || (b == minor && c > patch))) )) ||
        die "$VERSION isn't higher than the current $old. Phones would never be offered it."
      new=$VERSION
    else
      case ${PART:-patch} in
        major) new=$((major + 1)).0.0 ;;
        minor) new=$major.$((minor + 1)).0 ;;
        patch) new=$major.$minor.$((patch + 1)) ;;
        *) die "PART must be major, minor or patch." ;;
      esac
    fi
    # Android only installs an update whose build number is higher.
    next=$((build + 1))
    tmp=$(mktemp)
    sed "s/^version:.*/version: $new+$next/" pubspec.yaml >"$tmp"
    cat "$tmp" >pubspec.yaml
    rm -f "$tmp"
    echo "$old (build $build) -> $new (build $next)"
    echo "Next: make apk, upload it, then add version $new in the backoffice."
    ;;
  *) die "run this through make: make bump" ;;
esac
