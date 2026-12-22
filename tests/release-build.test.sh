#!/bin/sh
# Fake SDK to exercise release isolation and refusal to publish partial builds.
set -eu
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/source/scripts" "$tmp/source/rpm" "$tmp/mock" "$tmp/out"
cp scripts/build-release.sh "$tmp/source/scripts/"
printf 'Version: 1.6.3\nRelease: 1\n' > "$tmp/source/rpm/hutspot.spec"
cat > "$tmp/source/scripts/check-release-rpm.sh" <<'EOF'
#!/bin/sh
test "$(cat "$1")" = "$(cat .target)"
EOF
git -C "$tmp/source" init -q
git -C "$tmp/source" add .
git -C "$tmp/source" -c user.name=test -c user.email=test@example.invalid commit -qm source
commit=$(git -C "$tmp/source" rev-parse HEAD)
# Uncommitted files must not leak into release checkouts.
touch "$tmp/source/dirty"
printf 'Version: 99.0\nRelease: 99\n' > "$tmp/source/rpm/hutspot.spec"
cat > "$tmp/mock/sfdk" <<'EOF'
#!/bin/sh
set -eu
test ! -e dirty
grep -Fxq 'Version: 1.6.3' rpm/hutspot.spec
case "$1" in
    config) test ! -e .target; printf '%s\n' "${2##*-}" > .target ;;
    build)
        arch=$(cat .target)
        [ "${FAIL_ARCH:-}" != "$arch" ] || exit 1
        mkdir RPMS
        cp .target "RPMS/hutspot-1.6.3-1.$arch.rpm" ;;
    *) exit 1 ;;
esac
EOF
for tool in rpm rpm2cpio cpio; do
    printf '#!/bin/sh\nexit 0\n' > "$tmp/mock/$tool"
done
chmod +x "$tmp/mock/"*
export PATH="$tmp/mock:$PATH"
sh "$tmp/source/scripts/build-release.sh" "$tmp/out"
release_dir=$(find "$tmp/out" -mindepth 1 -maxdepth 1 -type d)
test "$(cat "$release_dir/SOURCE_COMMIT")" = "$commit"
(cd "$release_dir/RPMS" && sha256sum -c SHA256SUMS)
mkdir "$tmp/failure"
if FAIL_ARCH=armv7hl sh "$tmp/source/scripts/build-release.sh" "$tmp/failure"; then
    echo "Incomplete build was accepted" >&2; exit 1
fi
test -z "$(find "$tmp/failure" -name SHA256SUMS)"
echo "PASS: three isolated builds from the same commit; failed build has no release checksum manifest"
