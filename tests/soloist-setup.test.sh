#!/bin/bash
# Exercise the user-local installer without Spotify, systemd or a real key.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home"
mkdir -p "$HOME" "$tmp/bin"
export PATH="$tmp/bin:$PATH"
export SYSTEMCTL_TEST_LOG="$tmp/systemctl.log"
cat > "$tmp/bin/systemctl" <<'MOCK'
#!/bin/bash
printf '%s\n' "$*" >> "$SYSTEMCTL_TEST_LOG"
case "$*" in
    *ActiveState*) echo "${TEST_SERVICE_STATE:-inactive}";;
    *daemon-reload*) [[ ${TEST_RELOAD_FAIL:-0} = 0 ]];;
esac
MOCK
cat > "$tmp/soloist" <<'MOCK'
#!/bin/bash
[[ $1 == --version ]] || exit 1
echo "test executable"
MOCK
chmod +x "$tmp/bin/systemctl" "$tmp/soloist"
if sh "$root/scripts/setup-soloist.sh" >/dev/null 2>&1; then
    echo "Missing argument accepted" >&2; exit 1
fi
if sh "$root/scripts/setup-soloist.sh" "$tmp/missing" >/dev/null 2>&1; then
    echo "Missing executable accepted" >&2; exit 1
fi
if printf 'not a key\n' | sh "$root/scripts/setup-soloist.sh" "$tmp/soloist" >/dev/null 2>&1; then
    echo "Invalid key accepted" >&2; exit 1
fi
printf 'test-key-ONLY\n' | sh "$root/scripts/setup-soloist.sh" "$tmp/soloist"
unit="$HOME/.config/systemd/user/hutspot-soloist.service"
key="$HOME/.config/hutspot-soloist/soloist.env"
test -x "$HOME/.local/bin/soloist"
test "$(stat -c %a "$key")" = 600
test "$(stat -c %a "$(dirname "$key")")" = 700
grep -Fxq 'SOLOIST_API_KEY=test-key-ONLY' "$key"
grep -Fxq 'RestartPreventExitStatus=10' "$unit"
grep -Fxq 'Conflicts=librespot.service' "$unit"
grep -Fq 'ExecStart=/bin/env "PULSE_PROP_media.role=x-maemo"' "$unit"
grep -Fq -- '--api-key ${SOLOIST_API_KEY}' "$unit"
if grep -q 'test-key-ONLY' "$unit"; then echo "Key leaked to unit" >&2; exit 1; fi
if grep -q -- '--ws' "$unit"; then echo "Control port enabled without opt-in" >&2; exit 1; fi
grep -Fxq -- '--user daemon-reload' "$SYSTEMCTL_TEST_LOG"
if grep -Eq -- '--user (start|restart|try-restart)' "$SYSTEMCTL_TEST_LOG"; then
    echo "Setup unexpectedly starts playback" >&2; exit 1
fi
# An update must not request or replace the stored key.
sh "$root/scripts/setup-soloist.sh" "$tmp/soloist" </dev/null
grep -Fxq 'SOLOIST_API_KEY=test-key-ONLY' "$key"
if grep -q -- '--ws' "$unit"; then echo "Control port enabled without opt-in" >&2; exit 1; fi
sh "$root/scripts/setup-soloist.sh" "$tmp/soloist" --local-control </dev/null
grep -Fq -- '--ws 127.0.0.1:0' "$unit"
sh "$root/scripts/setup-soloist.sh" "$tmp/soloist" </dev/null
grep -Fq -- '--ws 127.0.0.1:0' "$unit"
sh "$root/scripts/setup-soloist.sh" "$tmp/soloist" --no-local-control </dev/null
if grep -q -- '--ws' "$unit"; then echo "Control port enabled without opt-in" >&2; exit 1; fi
# Failed reconfiguration keeps the previous binary, unit and key.
old_bin=$(sha256sum "$HOME/.local/bin/soloist")
old_unit=$(sha256sum "$unit")
cp "$tmp/soloist" "$tmp/new-soloist"
printf '\n# newer build\n' >> "$tmp/new-soloist"
if TEST_RELOAD_FAIL=1 sh "$root/scripts/setup-soloist.sh" "$tmp/new-soloist" --local-control </dev/null; then
    echo "Failed reload accepted" >&2; exit 1
fi
test "$old_bin" = "$(sha256sum "$HOME/.local/bin/soloist")"
test "$old_unit" = "$(sha256sum "$unit")"
if TEST_SERVICE_STATE=active sh "$root/scripts/setup-soloist.sh" "$tmp/new-soloist" </dev/null; then
    echo "Active receiver replaced" >&2; exit 1
fi
test "$old_bin" = "$(sha256sum "$HOME/.local/bin/soloist")"
# Failed first install preserves the saved key but not a partial installation.
export HOME="$tmp/fresh"
mkdir -p "$HOME"
if printf 'retry-test-key\n' | TEST_RELOAD_FAIL=1 sh "$root/scripts/setup-soloist.sh" "$tmp/soloist"; then
    echo "Failed first installation accepted" >&2; exit 1
fi
test ! -e "$HOME/.local/bin/soloist"
test ! -e "$HOME/.config/systemd/user/hutspot-soloist.service"
grep -Fxq 'SOLOIST_API_KEY=retry-test-key' "$HOME/.config/hutspot-soloist/soloist.env"
sh "$root/scripts/setup-soloist.sh" "$tmp/soloist" </dev/null
test -x "$HOME/.local/bin/soloist"
echo "PASS: stopped receiver required, failed setup recoverable, key and loopback preferences retained."
