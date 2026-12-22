#!/bin/sh
# User-level maintenance of Spotify's separately distributed official binary.
# Never reads, logs or puts a personal key in arguments.
set -eu
umask 077
bin="$HOME/.local/bin/soloist"
keyfile="$HOME/.config/hutspot-soloist/soloist.env"
unit=hutspot-soloist.service
unitfile="$HOME/.config/systemd/user/$unit"
fail() { printf '%s\n' "$*" >&2; exit 1; }
epoch() {
    # Official --version: soloist VERSION build UNIX_SECONDS (YYYYMMDD) ...
    printf '%s\n' "$1" | sed -n 's/.* build \([0-9][0-9]*\) .*/\1/p' | head -n 1
}
fresh() {
    b=$(epoch "$1")
    case $b in ''|*[!0-9]*) return 1;; esac
    n=$(date +%s)
    [ "$b" -le "$n" ] && [ "$((b + 7776000))" -gt "$n" ]
}
validated() {
    if v=$("$1" --version 2>&1); then
        :
    else
        case "$v" in
            *libatomic.so.1*|*libatomic.1.so*)
                fail "Soloist requires libatomic.so.1. Install the libatomic package from your Sailfish OS repositories (devel-su pkcon install libatomic), then retry. Existing installation was not changed.";;
            *"error while loading shared libraries"*|*"GLIBC_"*"not found"*)
                fail "Soloist needs compatible system libraries. Check your Sailfish OS version and architecture. Existing installation was not changed.";;
            *) fail "Soloist build cannot run or has expired. Existing installation was not changed.";;
        esac
    fi
    fresh "$v" || fail "Cannot verify a non-expired Soloist build. Existing installation was not changed."
    printf '%s\n' "$v"
}
stopped() {
    # Refuse to change binaries if systemd cannot prove this receiver is stopped.
    if ! state=$(systemctl --user show "$unit" --property=ActiveState --value 2>/dev/null); then
        # Some systemd versions return failure for a missing unit even when
        # they explicitly report not-found and inactive. Never treat a bus
        # error or an unknown/running service as safe.
        load=$(systemctl --user show "$unit" --property=LoadState --value 2>/dev/null) || :
        [ "$state" = inactive ] && [ "$load" = not-found ] ||
            fail "Cannot check Soloist service state."
    fi
    case "$state" in inactive|failed) ;; *) fail "Stop Soloist in Settings before maintenance.";; esac
}
if [ "$(id -u)" = 0 ]; then fail "Run Soloist maintenance as the ordinary user."; fi
action=${1:-status}
case "$action" in
status)
    if [ -x "$bin" ]; then
        printf 'version='
        "$bin" --version 2>/dev/null || printf 'unavailable\n'
    else
        printf 'version=not installed\n'
    fi
    if [ -s "$keyfile" ]; then printf 'key=present\n'; else printf 'key=missing\n'; fi
    if [ -f "$unitfile" ]; then printf 'unit=present\n'; else printf 'unit=missing\n'; fi
    if [ -x "$bin.previous" ]; then printf 'backup=present\n'; else printf 'backup=missing\n'; fi
    exit 0
    ;;
install|update|rollback|key|control) ;;
*) fail "Unknown maintenance operation.";;
esac
stopped
mkdir -p "$HOME/.local/bin" "$HOME/.config/hutspot-soloist"
chmod 700 "$HOME/.config/hutspot-soloist"
lock="$HOME/.config/hutspot-soloist/maintenance.lock"
mkdir "$lock" || fail "Another maintenance operation is running. If Hutspot crashed, remove the stale maintenance.lock directory after checking no update is running."
work=
keytmp=
cleanup() {
    [ -z "$keytmp" ] || rm -f "$keytmp"
    [ -z "$work" ] || rm -rf "$work"
    rmdir "$lock" 2>/dev/null || :
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
work=$(mktemp -d "$HOME/.local/bin/.soloist-maintenance.XXXXXX")
# use the current key only if already configured
case "$action" in
control)
    [ -s "$keyfile" ] && [ -f "$unitfile" ] && [ -x "$bin" ] || fail "Complete Soloist setup first."
    opt=${2:-}
    case "$opt" in --local-control|--no-local-control) ;; *) fail "Invalid control option.";; esac
    validated "$bin" >/dev/null
    stopped
    here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
    sh "$here/setup-soloist.sh" "$bin" "$opt" </dev/null >/dev/null 2>&1 ||
        fail "Could not reconfigure the managed Soloist service."
    printf 'Local control preference saved. Start Soloist when ready.\n'
    exit 0
    ;;
key)
    # A key can be saved before any receiver files exist.
    key=
    IFS= read -r key || fail "No API key entered."
    case $key in ''|*[!ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._~+/=-]*) fail "Invalid API key format.";; esac
    # Atomic in the same directory; never include the key in process arguments.
    keytmp=$(mktemp "$HOME/.config/hutspot-soloist/.key.XXXXXX")
    printf 'SOLOIST_API_KEY=%s\n' "$key" > "$keytmp"
    unset key
    stopped
    mv -f "$keytmp" "$keyfile"
    keytmp=
    if [ -f "$unitfile" ] && [ -x "$bin" ]; then
        printf 'API key saved. Start Soloist and pair again if needed.\n'
    else
        printf 'API key saved. Select Download and install.\n'
    fi
    exit 0
    ;;
rollback)
    [ -x "$bin.previous" ] || fail "No backup is available."
    validated "$bin.previous" >/dev/null
    install -m 755 "$bin.previous" "$work/candidate"
    stopped
    mv -f "$work/candidate" "$bin"
    printf 'Previous compatible build restored. Start Soloist when ready.\n'
    exit 0
    ;;
update)
    [ -s "$keyfile" ] && [ -f "$unitfile" ] || fail "Complete Soloist setup first."
    ;;
install)
    # A stale unit alone is not an installation. Repair missing receiver files.
    if [ -f "$unitfile" ] && [ -x "$bin" ]; then
        fail "Soloist is already configured. Use Download and update or Save API key."
    fi
    ;;
esac
case "$(uname -m)" in
    aarch64|arm64) arch=arm64;;
    armv7l|armv7hl) arch=arm32;;
    x86_64) arch=x86_64;;
    *) fail "No official Soloist build for this architecture.";;
esac
url="https://soloist-builds.spotifycdn.com/soloist_release_$arch.tar.gz"
curl -q --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    --connect-timeout 30 --max-time 300 --max-filesize 250000000 -o "$work/download.tar.gz" "$url" ||
    fail "Download failed. Your existing Soloist installation was not changed."
# Extract only the expected file, without honoring archive paths, links or permissions.
if ! tar -xOzf "$work/download.tar.gz" soloist > "$work/candidate" 2>/dev/null; then
    tar -xOzf "$work/download.tar.gz" ./soloist > "$work/candidate" 2>/dev/null ||
        fail "The official archive did not contain the expected executable."
fi
chmod 755 "$work/candidate"
candidate=$(validated "$work/candidate")
if [ -x "$bin" ]; then
    old=$("$bin" --version 2>&1 || :)
    oldepoch=$(epoch "$old")
    newepoch=$(epoch "$candidate")
    if [ -n "$oldepoch" ] && [ "$newepoch" -le "$oldepoch" ] && [ "$action" = update ]; then
        printf 'No newer official build is available. Your installed build was kept.\n'
        exit 0
    fi
fi
stopped
if [ -x "$bin" ]; then
    [ ! -d "$bin.previous" ] || fail "The previous-build path is a directory. Check the installation privately."
    install -m 755 "$bin" "$work/previous"
fi
if [ "$action" = install ]; then
    # Setup handles protected key storage. It reads the supplied key on stdin.
    here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
    opt=${2:---no-local-control}
    case "$opt" in --local-control|--no-local-control) ;; *) fail "Invalid control option.";; esac
    sh "$here/setup-soloist.sh" "$work/candidate" "$opt" >/dev/null 2>&1 ||
        fail "Soloist setup failed. Check the key format and user service configuration privately."
else
    # Preserve the existing unit, API key, paired session and cache verbatim.
    mv -f "$work/candidate" "$bin"
fi
# Only replace the fallback after a successful installation. If saving a
# fallback fails, the installed receiver remains usable.
if [ -f "$work/previous" ] && ! mv -f "$work/previous" "$bin.previous"; then
    printf 'Soloist installed, but the previous build could not be saved. Start the receiver when ready.\n'
else
    printf 'Soloist installed. Start the receiver when ready.\n'
fi
