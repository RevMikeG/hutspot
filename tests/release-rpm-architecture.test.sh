#!/bin/bash
# Exercise ELF verification without needing a full Sailfish SDK or RPM tooling.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/packages"
export TEST_VERSION=$(awk '/^Version:/ {print $2; exit}' rpm/hutspot.spec)
export TEST_RELEASE=$(awk '/^Release:/ {print $2; exit}' rpm/hutspot.spec)
cat > "$tmp/bin/rpm" <<'FAKE'
#!/bin/sh
case "$1" in
    -qp)
        case "$2" in
            --qf)
                case "$3" in
                    *FILEMODES*)
                        printf '%s\t-rwxr-xr-x\n' /usr/bin/hutspot /usr/share/hutspot/tools/setup-soloist.sh
                        mode=-rwxr-xr-x
                        [ "${TEST_BAD_MODE:-0}" != 1 ] || mode=-rw-r--r--
                        printf '%s\t%s\n' /usr/share/hutspot/tools/maintain-soloist.sh "$mode"
                        exit 0;;
                esac
                filename=${4##*/}; arch=${filename%.rpm}; arch=${arch##*.}
                printf 'hutspot %s %s %s' "$TEST_VERSION" "$TEST_RELEASE" "$arch" ;;
            --requires) printf '%s\n' curl amber-qml-plugin-mpris libatomic
                if [ "${TEST_64BIT_DEPS:-0}" = 1 ]; then
                    printf '%s\n' 'libc.so.6()(64bit)'
                fi ;;
            *) exit 2 ;;
        esac ;;
    -qpl)
        printf '%s\n' /usr/bin/hutspot /usr/share/applications/hutspot.desktop \
            /usr/share/hutspot/qml/hutspot.qml /usr/share/hutspot/qml/TermsGate.qml \
            /usr/share/hutspot/qml/pages/Terms.qml /usr/share/hutspot/legal/terms.md \
            /usr/share/hutspot/legal/privacy.md /usr/share/hutspot/qml/NativePlayback.js \
            /usr/share/hutspot/tools/setup-soloist.sh /usr/share/hutspot/tools/maintain-soloist.sh \
            /usr/share/hutspot/licenses/LICENSE /usr/share/hutspot/licenses/THIRD_PARTY_NOTICES.txt
        for p in pages/Home.qml components/HomeRow.qml pages/GuidedSetup.qml pages/SoloistMaintenance.qml pages/ContinueListening.qml pages/PlaybackQueue.qml LibraryState.js SearchCategory.js Spotify.js components/ListeningController.qml; do
            [ "$p" != pages/Home.qml ] || [ "${TEST_MISSING_HOME:-0}" != 1 ] || continue
            printf '/usr/share/hutspot/qml/%s\n' "$p"
        done
        for n in 86 108 128 172 256; do
            echo "/usr/share/icons/hicolor/${n}x${n}/apps/hutspot.png"
        done ;;
    *) exit 2 ;;
esac
FAKE
# The mock payload is the ELF header alone. Mock extraction delivers those
# bytes to the real verifier, without running any executable.
printf '#!/bin/sh\ncat "$1"\n' > "$tmp/bin/rpm2cpio"
printf '#!/bin/sh\ncat\n' > "$tmp/bin/cpio"
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"
prefix="$tmp/packages/hutspot-$TEST_VERSION-$TEST_RELEASE"
make_elf() {
    python3 - "$@" <<'PY'
import struct
import sys
from pathlib import Path
path, cls, machine = sys.argv[1:]
header = bytearray(64)
header[:6] = b'\x7fELF' + bytes([int(cls), 1])
struct.pack_into('<H', header, 18, int(machine))
Path(path).write_bytes(header)
PY
}
make_elf "$prefix.aarch64.rpm" 2 183
make_elf "$prefix.armv7hl.rpm" 1 40
make_elf "$prefix.i486.rpm" 1 3
sh scripts/check-release-rpm.sh "$prefix.aarch64.rpm" "$prefix.armv7hl.rpm" "$prefix.i486.rpm"
if TEST_BAD_MODE=1 sh scripts/check-release-rpm.sh "$prefix.aarch64.rpm" > "$tmp/fail" 2>&1; then
    echo "Incorrectly accepted non-executable helper" >&2; exit 1
fi
grep -q 'Missing executable permission' "$tmp/fail"
if TEST_MISSING_HOME=1 sh scripts/check-release-rpm.sh "$prefix.aarch64.rpm" > "$tmp/fail" 2>&1; then
    echo "Incorrectly accepted missing Home page" >&2; exit 1
fi
grep -q 'Missing /usr/share/hutspot/qml/pages/Home.qml' "$tmp/fail"
if TEST_64BIT_DEPS=1 sh scripts/check-release-rpm.sh "$prefix.armv7hl.rpm" > "$tmp/fail" 2>&1; then
    echo "Incorrectly accepted 64-bit dependencies in a 32-bit package" >&2
    exit 1
fi
grep -q '32-bit RPM has 64-bit library dependencies' "$tmp/fail"
for arch in armv7hl i486; do
    cp "$prefix.aarch64.rpm" "$prefix.$arch.rpm"
    if sh scripts/check-release-rpm.sh "$prefix.$arch.rpm" > "$tmp/fail" 2>&1; then
        echo "Incorrectly accepted AArch64 executable as $arch" >&2
        exit 1
    fi
    grep -q 'ELF architecture mismatch' "$tmp/fail"
done
echo 'PASS: all target ELF types accepted; stale AArch64 executable and incompatible dependencies rejected'
