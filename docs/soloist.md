# Spotify Soloist on Sailfish OS (experimental)

Hutspot Solo can manage a separately installed Spotify Soloist user service
instead of the legacy librespot service. Soloist is Spotify's own headless
Connect playback engine. Hutspot continues to browse the Spotify Web API and
control the selected Connect device; it does not embed Soloist, extract audio,
reuse librespot credentials, or bypass playback permissions.

## Before installing

- Sailfish OS must be able to execute Spotify's Linux binary. ARM64, ARM32
  and x86-64 downloads are provided, but Sailfish is not a documented tested
  platform. A newer glibc or other shared library may be required.
- A Premium account is required to generate a personal Soloist key. Visit
  [Spotify for Developers](https://developer.spotify.com/dashboard) and generate
  your own **Spotify Soloist API Key**. This is separate from Hutspot's Web API
  client ID and OAuth tokens.
- Read Spotify's [getting started guide](https://developer.spotify.com/personal/documentation/soloist/tutorials/getting-started)
  and use its official [downloads page](https://developer.spotify.com/personal/documentation/soloist/reference/downloads-and-updates).
  Do not share keys or redistribute Spotify's executable.
- The setup script requires a POSIX-compatible shell, id, stty, install, mktemp and systemd user services.
  No kernel or system-library replacement is needed or recommended.

## Install on your Jolla

Run as the ordinary user, not root. Download the archive appropriate for
`uname -m`; the example is for aarch64.

```sh
mkdir -p ~/soloist-download
cd ~/soloist-download
curl -fL -o soloist.tar.gz https://soloist-builds.spotifycdn.com/soloist_release_arm64.tar.gz
tar -xzf soloist.tar.gz
./soloist --version
```

If the version command fails (e.g. GLIBC not found), stop here. Do not replace
the handset's glibc. Report the non-secret error output.

From a clone of the `soloist-playback` branch:

```sh
sh scripts/setup-soloist.sh "$HOME/soloist-download/soloist"
```

Enter your personal Soloist key when prompted. The script saves it in an
owner-only environment file, places the separately downloaded executable under
`~/.local/bin`, and installs a static user service `hutspot-soloist.service`.
It does not enable any service at boot. Starting Soloist through systemd
stops the conflicting librespot service.

Never paste the key into GitHub, Hutspot's Web API client-ID setting, chat,
screenshots or logs. Soloist requires the key as a command-line argument;
process listings and systemd status/log output can therefore expose it.
The script avoids putting the literal key in the unit, command history or
repository. Do not publish raw process listings or service logs.

## Start playback

1. Build and install the current Hutspot Solo RPM from the `soloist-playback` branch using the
   Sailfish SDK (see the repository README).
2. In Settings, select **Spotify Soloist (experimental)** as the playback engine.
   Choose **Start Soloist** if it is stopped. Enable **Manage local playback**
   if you want Hutspot to start/stop the selected service automatically.
3. Pair the receiver using an official Spotify app on the same local network:
   select **Jolla (Soloist)** and play a track.
4. In Hutspot, sign into the same Spotify account, open Devices and choose
   **Reload Devices**. Long-press Jolla (Soloist) and choose **Set as Current**.

The service can be started and stopped without Hutspot:

```sh
systemctl --user start hutspot-soloist.service
systemctl --user is-active hutspot-soloist.service
systemctl --user stop hutspot-soloist.service
```

If startup fails, inspect the service journal locally and redact secrets
before reporting only the relevant failure. An inaccessible key, missing
library, Spotify account restriction or expired build can prevent startup.
By default no unauthenticated control port is opened.

## Updates and expiry

Spotify's builds expire 90 days after build time. Obtain the current archive
from the official download page and repeat extraction and setup.
The script preserves the key, data directory and device identity; it updates
the binary and restarts the service only if it was already running.
Exit status 10 stops automatic restart attempts until the binary is updated.
If you rotate the key, stop the service, remove the private environment file
and rerun setup to enter the new key; then start the service again.

## Testing checklist

- Initial executable compatibility on Sailfish (including glibc).
- Service starts, pairs and appears in the official Spotify device list.
- Audible playback, pause/resume, skip and volume via Hutspot.
- Existing remote Connect playback continues to work.
- Librespot and Soloist do not run concurrently as managed user units.
- Restart retains pairing and the selected engine.
- Podcast and audiobook playback depend on Spotify entitlement, API access,
  and Soloist support; these have not been verified.
- Missing service, failed start, and expired build are handled without
  exposing the key.

Offline installer regression test: `bash tests/soloist-setup.test.sh` (ordinary Linux user).


## Optional local spoken-audio playback (0.8-2)

Spotify's documented Web API start-playback endpoint lists tracks rather than
episodes. Soloist's official local control API supports playable episode URIs,
including the episode URIs returned for audiobook chapters. Audiobook playback
still depends on the account entitlement and the Soloist engine.

To explicitly enable local control on the Jolla, pull the updated source and run:

```sh
cd ~/hutspot-soloist
git pull --ff-only
sh scripts/setup-soloist.sh "$HOME/.local/bin/soloist" --local-control
systemctl --user start hutspot-soloist.service
"$HOME/.local/bin/soloist" ctl status --data-dir "$HOME/.local/share/hutspot-soloist"
```

The service binds the official, unauthenticated WebSocket API to 127.0.0.1
with a dynamic port. It is not exposed to other devices on the LAN; local
processes (including a browser able to access the port) may nevertheless control
playback, because Soloist does not authenticate local API clients. Enable it
only if you accept that limitation. Use `--no-local-control` to remove it.
No Spotify key is read by Hutspot to send these commands.

Select Soloist in Hutspot Settings, open an episode or chapter, and choose
**Play on Jolla (Soloist)** (or Resume). Hutspot uses the official ctl interface,
checks the reported item and playback status before seeking, and reports a
failure rather than assuming an acknowledged command has played. To control
another device, use **Play on selected Connect device**; the fresh Connect
device list is checked before making that request.

The browser now remains a child of the search or library page and has an
explicit Back button. Existing saved spoken-audio root pages migrate to Search.


## Media volume and transport controls (0.8-3)

The local transport controls use Soloist's official CLI, including pause, resume,
seek, next/previous, repeat, shuffle and volume. Its snapshots provide the
playing/paused state, position and volume. Control requests are serialized so
that a periodic status query cannot block a user pause request; status queries
are skipped while commands are queued. Other Connect devices use the original
Web API control path. The spoken-audio detail page also has a Pause/Resume
action for the current local item.

For Sailfish PulseAudio, the updated setup script launches Soloist with the
`PULSE_PROP_media.role=x-maemo` process environment property. It preserves the
opt-in local control setting and does not change system-wide volume levels.

The earlier standalone xpolicy override caused playback to fail on a tested
Jolla; do not install it. Version 0.8-4 experimentally requests a Sailfish
player audio resource for Soloist's process while local playback is active.
It releases the resource on pause and asks Soloist to pause if audio focus is
lost. This needs on-device testing, including calls, competing players, volume
buttons and playback after resume. The resource only applies while Hutspot is
running and local-control snapshots are available.

Run `node tests/soloist-state.test.js` for local snapshot/target regression checks.


## In-app maintenance (0.8-7)

In **Settings → Soloist setup and updates**, Hutspot checks the installed
binary's reported build timestamp, shows its remaining lifetime and warns
when 30 days or fewer remain. It checks on app startup and once per day
while the application is running. The expiry limit is not bypassed.

- To install initially, obtain your personal Soloist key from the official
  Spotify dashboard, enter it on the maintenance page, and explicitly
  enable local loopback controls if desired. Start the receiver and pair
  using the official Spotify app if necessary.
- To update, first stop the receiver using the page's Stop Soloist button.
  Tap Download and update. The architecture-specific archive is retrieved
  directly from Spotify over HTTPS and the executable is checked for
  compatibility and a newer, non-expired build. No executable is shipped
  in the RPM. Downloading only occurs at your request.
- The existing systemd unit, paired session, cache and private key remain
  unchanged. A previous compatible, unexpired build can be restored if
  the new build causes playback problems. Start Soloist again when ready.
- To change a personal key, stop the service before entering the new key.
  The key is passed through process stdin, not arguments, and written to
  a private owner-only environment file. It is never shown by the app.
- If an update cannot run on Sailfish, the previous executable is retained.
  If it has already expired, wait for a compatible official build rather
  than replacing system libraries or circumventing Spotify's expiry.

Playlist support uses Spotify's current Personal-tier playlist item and
library endpoints. Some playlists, including Spotify-curated playlists,
may remain inaccessible under Spotify's API rules. Removal acts on all
occurrences of the selected URI, rather than claiming to remove just one
duplicate; a confirmation explains this before the request is sent.

### Version 0.8-8

The installed binary and the presence (not contents) of its private key
file are now detected by a separate Qt process controller. The version
check times out rather than keeping the maintenance page busy forever.
If the RPM's helper scripts are missing, the page reports that explicitly;
normal playback is not affected. The key-entry field intentionally remains
blank when a key is already configured. Do not enter it again unless you
want to replace it. My Playlists is available directly from the main menu.

## Listening experience (0.9.0-1)

- Spotify's `resume_point` (including zero and `fully_played`) is authoritative.
  Hutspot fetches fresh chapter or episode metadata before resuming and uses
  the Spotify audiobook chapter list to locate the partially played chapter
  or first unfinished chapter. The existing `user-read-playback-position`
  scope is required; sign in again if the grant is missing.
- Hutspot saves confirmed local episode/chapter playback positions per Spotify
  account, including pauses and app shutdown, as a fallback only when Spotify
  provides no resume metadata. The detail page indicates the source. Cross-device
  progress depends on the position Spotify reports; local observations are not
  written to Spotify as resume metadata.
- From an audiobook's page, **Continue audiobook** uses the above chapter
  selection. Opening a chapter or episode defaults to resuming; **Play from
  beginning** is explicit.
- When a chapter started through the audiobook page finishes naturally,
  Hutspot looks up the next chapter using the Web API and starts it, provided
  local playback is still selected and the user has not paused or switched.
  This works while Hutspot is running, including when minimized, requires
  an available Web API connection and entitlement, and stops at the final
  chapter. If the receiver already started the next chapter, do not restart it.
- Main menu → **Continue listening** lists recent unfinished local spoken
  audio. Main menu or Playing pulley → **Playback queue** shows the
  Hutspot-managed queue and the read-only receiver queue. Long-press a
  track/chapter to add it or choose Play next; queued items may be reordered
  and removed. The Hutspot queue is session-local and takes priority at
  natural end-of-item transitions while the application is running.
  The receiver's own queue is independent and isn't rewritten or cleared.
- The Playing pulley also offers **Sleep timer** (15–90 minutes). It pauses
  the selected device if the app is still running at the deadline. An
  explicit pause cancels any in-flight automatic chapter selection.
- Playback speed is not implemented: Spotify's documented Soloist commands
  expose no speed setter. The local add-to-queue command accepts only music
  tracks; the separate Hutspot queue is how spoken items and reordering are
  supported without pretending to edit Spotify's own queue.

Run `node tests/listening-state.test.js` for the progress, sequencing and
queue regression checks. Actual playback timing, background execution and
chapter entitlement need device testing.

### Diagnosing missing Spotify resume metadata (0.9.0-2)

Settings → Spotify authentication displays whether Spotify's token response
confirms the playback-position permission. Choose **Save and sign in** for
a fresh authorization rather than refreshing the existing grant. An episode
or chapter's detail page distinguishes failed requests, unavailable permission,
and a successful response without a resume point. The app logs only the
content type, metadata status and permission status for this diagnostic, not
the token or raw response. A missing resume point does not erase local progress.

### Docked player controls (0.9.0-3)

The player-controls-and-hamburger navigation style uses a page-local bar on
browsing pages. Its buttons occupy separate full-height touch targets and route
through the same playback controller as the full Playing page. The bar stays
in place instead of hiding and reopening during scrolling. The show-delay
setting remains available for the legacy all-icons docked panel. The full
Playing page has its own controls and a hamburger shortcut to the same menu.


## Hutspot Solo 1.0 compatibility release

The launcher, cover and About page use the Hutspot Solo name and original
launcher artwork. Existing technical IDs stay the same for this release:
`hutspot` RPM/executable/desktop entry, `/hutspot` configuration namespace,
Qt's `wdehoog/hutspot` settings, and the `hutspot-soloist.service` user
receiver. The upgrade does not copy, export or reset credentials or data.

### Playback position (1.0.0-2)

The Playing screen and mini-player derive elapsed time from the active
Soloist snapshot's position, timestamp and speed. Paused or buffering
playback does not advance. A separate touch target handles taps and drags
on the progress bar, previews the target, and sends one seek for the same
item on release. The requested position stays visible until the receiver
confirms it or the command times out. Manual seeks do not count as natural
chapter completions. Other Connect devices still use the Web API.


## Hutspot Solo 1.1 — listening

The previous session-only managed queue now survives app restarts, separately
for each authenticated Spotify account. It does not alter the receiver queue.
On the Playing page, spoken audio has -15s/+30s buttons; previous/next navigate
the known audiobook or the podcast's Spotify display order when metadata permits
(the managed queue takes priority on Next). The sleep timer can stop playback
on a confirmed natural chapter/episode boundary on the local receiver, before
managed automatic advancement. If Spotify has already advanced itself, Hutspot
pauses that item. Manual selection and device transfers disarm boundary sleep.
Continue listening updates the most recent twelve locally known entries with
available Spotify resume metadata; it is not a complete Spotify listening history.
The documented Soloist CLI/WebSocket API has no playback-speed setter.
