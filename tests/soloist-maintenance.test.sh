#!/bin/sh
set -eu
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export HOME="$root/home"
export PATH="$root/mock:$PATH"
mkdir -p "$HOME/.local/bin" "$HOME/.config/hutspot-soloist" "$HOME/.config/systemd/user" "$root/mock" "$root/archive"
export MOCK_ROOT="$root"
cat > "$root/mock/systemctl" <<'EOF'
#!/bin/sh
case "$*" in
    *ActiveState*)
        [ ! -f "$MOCK_ROOT/bus-fails" ] || exit 1
        cat "$MOCK_ROOT/state"
        [ ! -f "$MOCK_ROOT/not-found" ] || exit 1
        ;;
    *LoadState*)
        [ ! -f "$MOCK_ROOT/bus-fails" ] || exit 1
        if [ -f "$MOCK_ROOT/not-found" ]; then echo not-found; exit 1; fi
        echo loaded
        ;;
    *) exit 0;;
esac
EOF
cat > "$root/mock/curl" <<'EOF'
#!/bin/sh
[ ! -f "$MOCK_ROOT/download-fails" ] || exit 22
while [ "$#" -gt 0 ]; do
 case "$1" in -o) cp "$MOCK_ROOT/soloist.tar.gz" "$2"; exit;; esac
 shift
done
exit 1
EOF
chmod +x "$root/mock/"*
now=$(date +%s)
make_binary() {
    printf '#!/bin/sh\nprintf "soloist 1.0 build %s (20261201) (linux/aarch64)\\n"\n' "$2" > "$1"
    chmod +x "$1"
}
make_archive() {
    make_binary "$root/archive/soloist" "$1"
    tar -czf "$root/soloist.tar.gz" -C "$root/archive" soloist
}
printf 'inactive\n' > "$root/state"
printf 'SOLOIST_API_KEY=fake_test_key\n' > "$HOME/.config/hutspot-soloist/soloist.env"
printf 'existing unit\n' > "$HOME/.config/systemd/user/hutspot-soloist.service"
make_binary "$HOME/.local/bin/soloist" "$((now - 20*86400))"
make_archive "$((now - 86400))"
script=scripts/maintain-soloist.sh
sh "$script" status | grep -q 'key=present'
printf 'active\n' > "$root/state"
if sh "$script" update; then echo 'Unexpected update during playback'; exit 1; fi
printf 'inactive\n' > "$root/state"
sh "$script" update
test -x "$HOME/.local/bin/soloist.previous"
"$HOME/.local/bin/soloist" --version | grep -q "$((now - 86400))"
grep -q '^existing unit$' "$HOME/.config/systemd/user/hutspot-soloist.service"
grep -q '^SOLOIST_API_KEY=fake_test_key$' "$HOME/.config/hutspot-soloist/soloist.env"
sh "$script" update | grep -q 'No newer'
make_archive "$((now - 91*86400))"
if sh "$script" update; then echo 'Expired update accepted'; exit 1; fi
"$HOME/.local/bin/soloist" --version | grep -q "$((now - 86400))"
# A downloaded build can fail to start on a clean device without libatomic.
printf '#!/bin/sh\necho "soloist: error while loading shared libraries: libatomic.so.1: cannot open shared object file" >&2\nexit 127\n' > "$root/archive/soloist"
tar -czf "$root/soloist.tar.gz" -C "$root/archive" soloist
current_hash=$(sha256sum "$HOME/.local/bin/soloist")
backup_hash=$(sha256sum "$HOME/.local/bin/soloist.previous")
if sh "$script" update > "$root/diagnostic" 2>&1; then
    echo 'Incompatible build accepted'; exit 1
fi
grep -q 'pkcon install libatomic' "$root/diagnostic"
[ "$current_hash" = "$(sha256sum "$HOME/.local/bin/soloist")" ]
[ "$backup_hash" = "$(sha256sum "$HOME/.local/bin/soloist.previous")" ]
# A failed or invalid download must leave the current binary and fallback intact.
current_hash=$(sha256sum "$HOME/.local/bin/soloist")
backup_hash=$(sha256sum "$HOME/.local/bin/soloist.previous")
touch "$root/download-fails"
if sh "$script" update; then echo 'Failed download accepted'; exit 1; fi
rm "$root/download-fails"
printf 'invalid archive' > "$root/soloist.tar.gz"
if sh "$script" update; then echo 'Invalid archive accepted'; exit 1; fi
[ "$current_hash" = "$(sha256sum "$HOME/.local/bin/soloist")" ]
[ "$backup_hash" = "$(sha256sum "$HOME/.local/bin/soloist.previous")" ]
sh "$script" rollback
"$HOME/.local/bin/soloist" --version | grep -q "$((now - 20*86400))"
# An expired backup cannot be restored over a working receiver.
make_binary "$HOME/.local/bin/soloist.previous" "$((now - 91*86400))"
if sh "$script" rollback; then echo 'Expired backup accepted'; exit 1; fi
"$HOME/.local/bin/soloist" --version | grep -q "$((now - 20*86400))"
printf 'new_fake_test_key\n' | sh "$script" key
grep -q '^SOLOIST_API_KEY=new_fake_test_key$' "$HOME/.config/hutspot-soloist/soloist.env"
test "$(stat -c %a "$HOME/.config/hutspot-soloist/soloist.env")" = 600
# Existing installations can change the local-control preference only when stopped.
mkdir -p "$HOME/.local/share/hutspot-soloist"
printf 'stored pairing\n' > "$HOME/.local/share/hutspot-soloist/pairing-test"
printf 'active\n' > "$root/state"
if sh "$script" control --local-control; then echo 'Changed running service'; exit 1; fi
printf 'inactive\n' > "$root/state"
sh "$script" control --local-control
grep -Fq -- '--ws 127.0.0.1:0' "$HOME/.config/systemd/user/hutspot-soloist.service"
sh "$script" control --no-local-control
if grep -q -- '--ws' "$HOME/.config/systemd/user/hutspot-soloist.service"; then echo 'Control was not disabled'; exit 1; fi
grep -Fxq 'SOLOIST_API_KEY=new_fake_test_key' "$HOME/.config/hutspot-soloist/soloist.env"
grep -Fxq 'stored pairing' "$HOME/.local/share/hutspot-soloist/pairing-test"
# First installation with no binary, service file or saved key.
# systemd can still report a stale inactive service; do not rely on that for installation.
export HOME="$root/fresh-home"
mkdir -p "$HOME"
touch "$root/bus-fails"
if printf 'first_install_test_key\n' | sh "$script" key; then echo 'Key changed without a service-state check'; exit 1; fi
rm "$root/bus-fails"
touch "$root/not-found"
if printf 'bad key\n' | sh "$script" key; then echo 'Invalid key accepted'; exit 1; fi
test ! -e "$HOME/.config/hutspot-soloist/soloist.env"
printf 'first_install_test_key\n' | sh "$script" key | grep -q 'Download and install'
test ! -e "$HOME/.config/systemd/user/hutspot-soloist.service"
test ! -e "$HOME/.local/bin/soloist"
grep -Fxq 'SOLOIST_API_KEY=first_install_test_key' "$HOME/.config/hutspot-soloist/soloist.env"
test "$(stat -c %a "$HOME/.config/hutspot-soloist/soloist.env")" = 600
touch "$root/download-fails"
if sh "$script" install --local-control </dev/null; then echo 'Failed download accepted'; exit 1; fi
rm "$root/download-fails"
grep -Fxq 'SOLOIST_API_KEY=first_install_test_key' "$HOME/.config/hutspot-soloist/soloist.env"
make_archive "$((now - 86400))"
sh "$script" install --local-control </dev/null
rm "$root/not-found"
test -x "$HOME/.local/bin/soloist"
grep -Fq -- '--ws 127.0.0.1:0' "$HOME/.config/systemd/user/hutspot-soloist.service"
grep -Fxq 'SOLOIST_API_KEY=first_install_test_key' "$HOME/.config/hutspot-soloist/soloist.env"
# Incomplete installation: unit remains, executable is missing.
mkdir -p "$HOME/.local/share/hutspot-soloist"
printf 'stored pairing\n' > "$HOME/.local/share/hutspot-soloist/pairing-test"
rm "$HOME/.local/bin/soloist"
sh "$script" install --local-control </dev/null
test -x "$HOME/.local/bin/soloist"
grep -Fxq 'SOLOIST_API_KEY=first_install_test_key' "$HOME/.config/hutspot-soloist/soloist.env"
grep -Fxq 'stored pairing' "$HOME/.local/share/hutspot-soloist/pairing-test"
# Incomplete installation: executable remains, unit is missing.
rm "$HOME/.config/systemd/user/hutspot-soloist.service"
sh "$script" install --no-local-control </dev/null
test -f "$HOME/.config/systemd/user/hutspot-soloist.service"
grep -Fxq 'SOLOIST_API_KEY=first_install_test_key' "$HOME/.config/hutspot-soloist/soloist.env"
if sh "$script" install --local-control </dev/null; then echo 'Complete installation incorrectly replaced'; exit 1; fi
echo 'Soloist maintenance regression checks passed'
