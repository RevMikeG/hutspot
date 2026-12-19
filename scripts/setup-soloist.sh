#!/bin/sh
# Configure a separately downloaded official Spotify Soloist executable.
# Run as the regular Sailfish user, not via devel-su.
set -eu
umask 077
if [ "$(id -u)" -eq 0 ]; then
    echo "Run as your ordinary Sailfish user, not root." >&2
    exit 1
fi
if [ "$#" -lt 1 ] || [ "$#" -gt 2 ] || [ ! -f "${1:-}" ] || [ ! -x "${1:-}" ]; then
    echo "Usage: sh scripts/setup-soloist.sh /path/to/extracted/soloist [--local-control|--no-local-control]" >&2
    exit 1
fi
source_binary=$1
case $source_binary in
    */*) ;;
    *) source_binary=./$source_binary ;;
esac
if ! "$source_binary" --version; then
    echo "Soloist could not run on this system; no installation was attempted." >&2
    exit 1
fi
bin_dir="$HOME/.local/bin"
config_dir="$HOME/.config/hutspot-soloist"
unit_dir="$HOME/.config/systemd/user"
key_file="$config_dir/soloist.env"
unit_file="$unit_dir/hutspot-soloist.service"
ws_args=
case ${2:-} in
    --local-control)
        ws_args=' --ws 127.0.0.1:0'
        echo "Enabling unauthenticated loopback-only Soloist control. Other local processes may access it." >&2 ;;
    --no-local-control) ;;
    '')
        # Preserve an existing explicit opt-in across binary updates.
        if [ -f "$unit_file" ] && grep -Fq -- '--ws 127.0.0.1:0' "$unit_file"; then
            ws_args=' --ws 127.0.0.1:0'
        fi ;;
    *)
        echo "Unknown setup option." >&2
        exit 1 ;;
esac
mkdir -p "$bin_dir" "$config_dir" "$unit_dir"
chmod 700 "$config_dir"
tty_state=
stage=
cleanup() {
    if [ -n "$tty_state" ]; then
        stty "$tty_state" 2>/dev/null || :
    fi
    if [ -n "$stage" ]; then
        rm -f "$stage"
    fi
}
trap cleanup 0
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

if [ ! -s "$key_file" ]; then
    printf 'Enter your personal Spotify Soloist API key (input is hidden): ' >&2
    if [ -t 0 ]; then
        tty_state=$(stty -g)
        stty -echo
    fi
    key=
    if ! IFS= read -r key; then
        printf '\nNo API key entered.\n' >&2
        exit 1
    fi
    if [ -n "$tty_state" ]; then
        stty "$tty_state"
        tty_state=
    fi
    printf '\n' >&2
    case $key in
        ''|*[!ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._~+/=-]*)
            echo "Empty or unsupported key format; obtain a key from the Spotify developer dashboard." >&2
            exit 1 ;;
    esac
    printf 'SOLOIST_API_KEY=%s\n' "$key" > "$key_file"
    unset key
fi
chmod 600 "$key_file"

# Replace the executable atomically, including when an earlier build is running.
stage=$(mktemp "$bin_dir/.soloist.XXXXXX")
install -m 755 "$source_binary" "$stage"
mv -f "$stage" "$bin_dir/soloist"
stage=
{
cat <<'UNIT'
[Unit]
Description=Spotify Soloist for Hutspot
After=network.target
Conflicts=librespot.service

[Service]
Type=simple
EnvironmentFile=%h/.config/hutspot-soloist/soloist.env
UNIT
printf '%s%s\n' 'ExecStart=/bin/env "PULSE_PROP_media.role=x-maemo" %h/.local/bin/soloist --device-name "Jolla (Soloist)" --api-key ${SOLOIST_API_KEY} --data-dir %h/.local/share/hutspot-soloist --cache-dir %h/.cache/hutspot-soloist --cache-size 500' "$ws_args"
cat <<'UNIT'
Restart=on-failure
RestartSec=10
RestartPreventExitStatus=10

# Static user service: Hutspot or the user starts it; do not enable at boot.
UNIT
} > "$unit_file"
chmod 644 "$unit_file"
systemctl --user daemon-reload
systemctl --user try-restart hutspot-soloist.service
echo "Soloist installed. In Hutspot select Spotify Soloist under Settings > Playback engine."
