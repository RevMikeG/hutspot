#!/bin/sh
# Configure a separately downloaded official Spotify Soloist executable.
# Run as the regular Sailfish user, not via devel-su.
set -eu
umask 077
fail() { printf '%s\n' "$*" >&2; exit 1; }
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
bin_file="$bin_dir/soloist"
stopped() {
    if ! state=$(systemctl --user show hutspot-soloist.service --property=ActiveState --value 2>/dev/null); then
        load=$(systemctl --user show hutspot-soloist.service --property=LoadState --value 2>/dev/null) || :
        [ "$state" = inactive ] && [ "$load" = not-found ] || fail "Cannot check Soloist service state."
    fi
    case "$state" in inactive|failed) ;; *) fail "Stop Soloist before installing or reconfiguring it.";; esac
}
stopped
# Managed paths must be files, not directories that mv could move into.
for file in "$bin_file" "$unit_file" "$key_file"; do
    [ ! -L "$file" ] && { [ ! -e "$file" ] || [ -f "$file" ]; } || fail "A managed Soloist path is not a regular file. Check the installation privately."
done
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
key_stage=
stage=
unit_stage=
bin_backup=
unit_backup=
bin_replaced=0
unit_replaced=0
committed=0
cleanup() {
    if [ -n "$tty_state" ]; then
        stty "$tty_state" 2>/dev/null || :
    fi
    # Restore the previous files on a failed reload, failed replacement or
    # interrupt. A separately saved key is retained intentionally for retries.
    restore_failed=0
    if [ "$committed" = 0 ]; then
        if [ "$bin_replaced" = 1 ]; then
            if [ -n "$bin_backup" ]; then mv -f "$bin_backup" "$bin_file" || restore_failed=1
            else rm -f "$bin_file" || restore_failed=1; fi
        fi
        if [ "$unit_replaced" = 1 ]; then
            if [ -n "$unit_backup" ]; then mv -f "$unit_backup" "$unit_file" || restore_failed=1
            else rm -f "$unit_file" || restore_failed=1; fi
            systemctl --user daemon-reload >/dev/null 2>&1 || :
        fi
    fi
    for file in "$key_stage" "$stage" "$unit_stage"; do
        [ -z "$file" ] || rm -f "$file" || :
    done
    if [ "$restore_failed" = 0 ]; then
        for file in "$bin_backup" "$unit_backup"; do
            [ -z "$file" ] || rm -f "$file" || :
        done
    else
        echo "Could not restore all previous files. Backup files were retained for manual recovery." >&2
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
    key_stage=$(mktemp "$config_dir/.key.XXXXXX")
    printf 'SOLOIST_API_KEY=%s\n' "$key" > "$key_stage"
    unset key
    stopped
    mv -f "$key_stage" "$key_file"
    key_stage=
fi
chmod 600 "$key_file"

# Stage both files beside their eventual destinations and preserve the
# previous versions until systemd accepts the new configuration.
stage=$(mktemp "$bin_dir/.soloist.XXXXXX")
install -m 755 "$source_binary" "$stage"
unit_stage=$(mktemp "$unit_dir/.hutspot-soloist.XXXXXX")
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
} > "$unit_stage"
chmod 644 "$unit_stage"
if [ -f "$bin_file" ]; then
    bin_backup=$(mktemp "$bin_dir/.soloist-backup.XXXXXX")
    cp -p "$bin_file" "$bin_backup"
fi
if [ -f "$unit_file" ]; then
    unit_backup=$(mktemp "$unit_dir/.hutspot-soloist-backup.XXXXXX")
    cp -p "$unit_file" "$unit_backup"
fi
stopped
# Mark before moving so a signal between commands still restores the old file.
bin_replaced=1
mv -f "$stage" "$bin_file"
stage=
unit_replaced=1
mv -f "$unit_stage" "$unit_file"
unit_stage=
systemctl --user daemon-reload || fail "Could not reload the user service. Restoring the previous receiver configuration."
committed=1
# Do not start or restart a receiver as a side effect of setup.
echo "Soloist installed. In Hutspot select Spotify Soloist under Settings > Playback engine."
