#!/bin/sh
# Read-only package checks for a candidate built with the Sailfish SDK.
# Run from the repository root on a host with rpm, rpm2cpio and GNU cpio.
set -eu
[ "$#" -gt 0 ] || { echo "Usage: sh scripts/check-release-rpm.sh RPMS/hutspot-*.rpm" >&2; exit 2; }
for tool in rpm rpm2cpio cpio od mktemp; do
    command -v "$tool" >/dev/null || { echo "The $tool command is required." >&2; exit 2; }
done
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
trap 'exit 1' HUP INT TERM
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
        /usr/share/hutspot/qml/pages/Home.qml \
        /usr/share/hutspot/qml/components/HomeRow.qml \
        /usr/share/hutspot/qml/pages/GuidedSetup.qml \
        /usr/share/hutspot/qml/pages/SoloistMaintenance.qml \
        /usr/share/hutspot/qml/pages/ContinueListening.qml \
        /usr/share/hutspot/qml/pages/PlaybackQueue.qml \
        /usr/share/hutspot/qml/LibraryState.js \
        /usr/share/hutspot/qml/SearchCategory.js \
        /usr/share/hutspot/qml/Spotify.js \
        /usr/share/hutspot/qml/components/ListeningController.qml \
        /usr/share/hutspot/tools/setup-soloist.sh \
        /usr/share/hutspot/tools/maintain-soloist.sh; do
        printf '%s\n' "$files" | grep -Fxq "$required" || fail "Missing $required"
    done
    modes=$(rpm -qp --qf '[%{FILENAMES}\t%{FILEMODES:perms}\n]' "$pkg") || fail "Could not read file modes"
    for executable in /usr/bin/hutspot /usr/share/hutspot/tools/setup-soloist.sh /usr/share/hutspot/tools/maintain-soloist.sh; do
        printf '%s\n' "$modes" | awk -F '\t' -v path="$executable" '$1 == path && $2 ~ /^-..x/ { found=1 } END { exit !found }' ||
            fail "Missing executable permission on $executable"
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
    for required in curl amber-qml-plugin-mpris libatomic; do
        printf '%s\n' "$requires" | grep -Eq "^$required([[:space:]]|$)" || fail "Missing dependency $required"
    done
    # The RPM header can claim a different architecture from a stale binary.
    # Extract only the executable to a temporary file; never install or run it.
    arch=${meta##* }
    case "$arch" in
        aarch64) expected_class=0201; expected_machine=b700 ;;
        armv7hl) expected_class=0101; expected_machine=2800 ;;
        i486) expected_class=0101; expected_machine=0300 ;;
        *) fail "Unsupported release architecture: $arch" ;;
    esac
    [ "${pkg##*/}" = "hutspot-$version-$release.$arch.rpm" ] ||
        fail "Filename does not match package architecture: $arch"
    rpm2cpio "$pkg" > "$scratch/payload.cpio" || fail "Could not extract RPM payload"
    cpio --quiet -i --to-stdout './usr/bin/hutspot' 'usr/bin/hutspot' \
        < "$scratch/payload.cpio" > "$scratch/hutspot" || fail "Could not extract executable"
    elf_hex() { od -An -v -tx1 -j "$1" -N "$2" "$scratch/hutspot" | tr -d '[:space:]'; }
    [ "$(elf_hex 0 4)" = 7f454c46 ] || fail "Application executable is not ELF"
    actual_class=$(elf_hex 4 2)
    actual_machine=$(elf_hex 18 2)
    [ "$actual_class" = "$expected_class" ] && [ "$actual_machine" = "$expected_machine" ] ||
        fail "ELF architecture mismatch: $arch expects $expected_class/$expected_machine, found $actual_class/$actual_machine. Build each target in a clean checkout."
    if [ "$arch" != aarch64 ] && printf '%s\n' "$requires" | grep -Fq '(64bit)'; then
        fail "32-bit RPM has 64-bit library dependencies"
    fi
    echo "PASS: $meta (verified ELF architecture)"
done
