#!/bin/sh
# Build and verify all release RPMs from one committed source revision.
# Run on a development host with the Sailfish SDK and RPM inspection tools.
set -eu
fail() { printf '%s\n' "$*" >&2; exit 1; }
[ "$#" -le 1 ] || fail "Usage: sh scripts/build-release.sh [output parent]"
for tool in git sfdk rpm rpm2cpio cpio sha256sum; do
    command -v "$tool" >/dev/null || fail "Required command missing: $tool"
done
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
commit=$(git -C "$root" rev-parse HEAD)
spec=$(git -C "$root" show "$commit:rpm/hutspot.spec")
version=$(printf '%s\n' "$spec" | awk '/^Version:/ {print $2; exit}')
release=$(printf '%s\n' "$spec" | awk '/^Release:/ {print $2; exit}')
case "$version:$release" in *[!0-9.:]*|:*|*:) fail "Invalid package version";; esac
sdk=${SAILFISH_SDK_VERSION:-5.1.0.11}
out=${1:-"$HOME/sailfish-dev"}
mkdir -p "$out"
out=$(CDPATH= cd -- "$out" && pwd)
release_dir=$(mktemp -d "$out/hutspot-$version-release.XXXXXX")
printf '%s\n' "$commit" > "$release_dir/SOURCE_COMMIT"
mkdir "$release_dir/RPMS"
printf 'Building %s-%s from %s in %s\n' "$version" "$release" "$commit" "$release_dir"
# Each build has its own checkout and build products. Local uncommitted
# changes, previous architecture binaries and repository RPMS are excluded.
for arch in aarch64 armv7hl i486; do
    checkout="$release_dir/$arch"
    git clone --quiet --no-local --no-checkout "$root" "$checkout"
    git -C "$checkout" checkout --quiet --detach "$commit"
    (
        cd "$checkout"
        sfdk config "target=SailfishOS-$sdk-$arch"
        sfdk build
        pkg="RPMS/hutspot-$version-$release.$arch.rpm"
        [ -f "$pkg" ] || fail "Expected RPM missing: $pkg"
        sh scripts/check-release-rpm.sh "$pkg"
        cp "$pkg" "$release_dir/RPMS/"
    )
done
(
    cd "$release_dir/RPMS"
    sha256sum "hutspot-$version-$release.aarch64.rpm" \
        "hutspot-$version-$release.armv7hl.rpm" \
        "hutspot-$version-$release.i486.rpm" > SHA256SUMS
    sha256sum -c SHA256SUMS
)
printf '\nRelease files: %s/RPMS\nSource commit: %s\n' "$release_dir" "$commit"
