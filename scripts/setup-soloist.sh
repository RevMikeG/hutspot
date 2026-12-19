#!/bin/bash
# Configure a separately downloaded official Spotify Soloist executable.
# Run as the regular Sailfish user, not via devel-su.
set -euo pipefail
umask 077
if [[ ${EUID} -eq 0 ]]; then
    echo "Run as your ordinary Sailfish user, not root." >&2
    exit 1
fi
if [[ $# -ne 1 || ! -f $1 || ! -x $1 ]]; then
    echo "Usage: bash scripts/setup-soloist.sh /path/to/extracted/soloist" >&2
    exit 1
fi
source_binary=$1
if ! "$source_binary" --version; then
    echo "Soloist could not run on this system; no installation was attempted." >&2
    exit 1
fi
bin_dir="$HOME/.local/bin"
config_dir="$HOME/.config/hutspot-soloist"
unit_dir="$HOME/.config/systemd/user"
key_file="$config_dir/soloist.env"
mkdir -p "$bin_dir" "$config_dir" "$unit_dir"
chmod 700 "$config_dir"
if [[ ! -s "$key_file" ]]; then
    printf 'Enter your personal Spotify Soloist API key (input is hidden): ' >&2
    IFS= read -r -s key
    printf '\n' >&2
    if [[ ! $key =~ ^[A-Za-z0-9._~+/=-]+$ ]]; then
        echo "Empty or unsupported key format; obtain a key from the Spotify developer dashboard." >&2
        exit 1
    fi
    printf 'SOLOIST_API_KEY=%s\n' "$key" > "$key_file"
    unset key
fi
chmod 600 "$key_file"

# Replace the executable atomically, including when an earlier build is running.
stage=$(mktemp "$bin_dir/.soloist.XXXXXX")
trap 'rm -f "$stage"' EXIT
install -m 755 "$source_binary" "$stage"
mv -f "$stage" "$bin_dir/soloist"
cat > "$unit_dir/hutspot-soloist.service" <<'UNIT'
[Unit]
Description=Spotify Soloist for Hutspot
After=network.target
Conflicts=librespot.service

[Service]
Type=simple
EnvironmentFile=%h/.config/hutspot-soloist/soloist.env
ExecStart=%h/.local/bin/soloist --device-name "Jolla (Soloist)" --api-key ${SOLOIST_API_KEY} --data-dir %h/.local/share/hutspot-soloist --cache-dir %h/.cache/hutspot-soloist --cache-size 500
Restart=on-failure
RestartSec=10
RestartPreventExitStatus=10

# Static user service: Hutspot or the user starts it; do not enable at boot.
UNIT
chmod 644 "$unit_dir/hutspot-soloist.service"
systemctl --user daemon-reload
systemctl --user try-restart hutspot-soloist.service
echo "Soloist installed. In Hutspot select Spotify Soloist under Settings > Playback engine."
