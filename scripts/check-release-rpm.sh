#!/bin/sh
# Read-only package checks for a candidate built with the Sailfish SDK.
# Run from the repository root on a host with the rpm command available.
set -eu
[ "$#" -gt 0 ] || { echo "Usage: sh scripts/check-release-rpm.sh RPMS/hutspot-*.rpm" >&2; exit 2; }
command -v rpm >/dev/null || { echo "The rpm query tool is required." >&2; exit 2; }
version=$(awk '/^Version:/ {print $2; exit}' rpm/hutspot.spec)
release=$(awk '/^Release:/ {print $2; exit}' rpm/hutspot.spec)
fail() { echo "$pkg: $*" >&2; exit 1; }
for pkg in "$@"; do
    [ -f "$pkg" ] || fail "Package file missing"
    meta=$(rpm -qp --qf '%{NAME} %{VERSION} %{RELEASE} %{ARCH}' "$pkg") || fail "Could not read RPM metadata"
    case "$meta" in "hutspot $version $release "*) ;; *) fail "Unexpected package identity: $meta";; esac
    files=$(rpm -qpl "$pkg") || fail "Could not read RPM file list"
    for required in /usr/bin/hutspot /usr/share/applications/hutspot.desktop \
        /usr/share/hutspot/qml/hutspot.qml \
        /usr/share/hutspot/qml/TermsGate.qml \
        /usr/share/hutspot/qml/pages/Terms.qml \
        /usr/share/hutspot/legal/terms.md \
        /usr/share/hutspot/legal/privacy.md \
        /usr/share/hutspot/qml/NativePlayback.js \
        /usr/share/hutspot/tools/setup-soloist.sh \
        /usr/share/hutspot/tools/maintain-soloist.sh; do
        printf '%s\n' "$files" | grep -Fxq "$required" || fail "Missing $required"
    done
    for n in 86 108 128 172 256; do
        printf '%s\n' "$files" | grep -Fxq "/usr/share/icons/hicolor/${n}x${n}/apps/hutspot.png" ||
            fail "Missing ${n}px launcher icon"
    done
    for notice in LICENSE THIRD_PARTY_NOTICES.txt; do
        printf '%s\n' "$files" | grep -Fxq "/usr/share/hutspot/licenses/$notice" || fail "Missing licence notice $notice"
    done
    if printf '%s\n' "$files" | grep -Eq '/(soloist|soloist\.exe|soloist\.env|credentials\.json|WebAuth\.qml|DevicePixelRatioHack\.js)$'; then
        fail "Contains an unexpected receiver executable, credential file or obsolete browser component"
    fi
    requires=$(rpm -qp --requires "$pkg") || fail "Could not query dependencies"
    for required in curl amber-qml-plugin-mpris; do
        printf '%s\n' "$requires" | grep -Eq "^$required([[:space:]]|$)" || fail "Missing dependency $required"
    done
    echo "PASS: $meta"
done
