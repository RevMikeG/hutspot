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
grep -Fxq -- '--user try-restart hutspot-soloist.service' "$SYSTEMCTL_TEST_LOG"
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
echo "PASS: installer rejects bad input, retains credentials, and preserves explicit loopback-only control preference."
