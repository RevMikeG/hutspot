# Hutspot Solo

![Hutspot Solo launcher icon](icons/128x128/hutspot.png)

Hutspot Solo is an independent Spotify client for Sailfish OS, developed from
the original MIT-licensed [Hutspot project](https://github.com/sailfish-spotify/hutspot).
It provides music, audiobook and podcast browsing and playback using Spotify
Connect or a separately installed official Spotify Soloist receiver.

## 1.2.0-1 — Your Library and discovery

- Your Library includes playlists, liked songs, saved albums and audiobooks,
  followed artists and shows, saved podcast episodes, Spotify's recently
  played music, and recent podcast releases from followed shows.
- Filter and sort loaded items in each section, with explicit pagination.
  A bounded, five-minute in-memory cache speeds up returning to a section;
  it is isolated to the signed-in account and invalidated by library changes.
- New podcast episodes checks five followed shows per page and up to ten
  Spotify-listed episodes per show, showing known publication dates within
  30 days; use Load more shows for further subscriptions.
- Music search offers explicit album, artist, playlist and track selectors,
  and spoken search includes individual podcast episodes.
- Playlist creation, edit, add/remove and move up/down remain available;
  editable playlists also support move to top/end. Artist, album and show
  library membership uses Spotify's current generic library API.

## 1.1.0-1 — listening improvements

- Spoken-audio controls: 15 seconds back, 30 seconds forward, previous and
  next chapter or episode (in the show's displayed order).
- End-of-chapter / episode sleep timer on Jolla; normal timed sleep remains.
- Hutspot-managed queue stored per Spotify account across restarts.
- Continue listening refreshes available Spotify resume information for the
  twelve most recent locally known items. Playback always checks fresh metadata.
- Help removed from navigation menus; About updated and accessible in Settings.

Playback speed still has no documented Soloist setter. End-of-item sleep and
automatic sequencing require Hutspot Solo to be running and a local receiver.

## 1.0 — new identity

- Music, playlists, podcasts and audiobooks; local and remote playback controls.
- Spotify resume metadata with a local-only fallback, automatic audiobook
  chapter advancement, Continue listening, managed queue and sleep timer.
- A page-local docked mini-player and hamburger menu.
- In-app Soloist build checks, official updates and rollback.

A Premium Spotify account, supported content and the appropriate API
permissions are required. Spotify playback speed is not currently exposed
by the documented Soloist controls. No Spotify binary, personal API key,
or content is included. This is not an official Spotify application.

### Upgrade and build

Install the new RPM over the existing Hutspot 0.9.0 installation. The visible
launcher name and icon change to Hutspot Solo, but the package name, executable,
desktop ID, QSettings application name, configuration paths and Soloist service
remain unchanged in this compatibility release. Existing authentication,
receiver pairing and private keys, book progress, preferences and playlists
therefore do not require a data migration. A future package-ID change will
require separate migration testing.

On a Sailfish SDK host with the existing development checkout:

```sh
cd ~/sailfish-dev/hutspot-soloist
git switch soloist-playback
git pull --ff-only
sfdk config target=SailfishOS-5.1.0.11-aarch64
sfdk build
```

Install `hutspot-1.2.0-1.aarch64.rpm`. For setup and maintenance of the
receiver, follow [Soloist setup and updates](docs/soloist.md).

The original developer credits remain in the About page and [MIT license](LICENSE).
The new launcher is an original design; the editable master is
[icons/hutspot-solo.svg](icons/hutspot-solo.svg).

## Development history

The following sections describe earlier builds and are retained for reference.

Hutspot is a Spotify 'controller' for  Sailfish OS. You can browse/search albums, artists, playlists and tracks. Playing the music is done on an 'connect' device. It requires a premium Spotify account.

Documentation can be found at [sailfish-spotify.github.io/hutspot](https://sailfish-spotify.github.io/hutspot/)

## Experimental 0.6 authentication branch

This branch replaces the active Spotify OAuth client with Authorization Code
with PKCE (S256) and a state-validated IPv4 loopback callback. It opens the
system browser, handles fragmented HTTP requests and ignores unrelated callbacks.
The app never asks for or embeds a client secret in the new authentication
implementation. The original public application ID is the default; its
registration and Spotify's eligibility rules are outside this project's control.

### If authentication still fails

1. Use the [Spotify developer dashboard](https://developer.spotify.com/dashboard)
   and register a personal Web API app if you are eligible.
2. Register exactly `http://127.0.0.1:8888/` as a redirect URI.
3. In Hutspot Settings, enter the app's **client ID** (not its client secret) and
   choose **Save and sign in**. Account allowlisting and API availability are
   governed by Spotify; personal registrations can have restricted API access.
4. Complete the browser permissions prompt and return to Hutspot. The callback
   page only acknowledges receipt; Hutspot displays the token exchange outcome.
5. A new login is required when upgrading. Refresh tokens are stored in
   owner-only user-local Qt settings, not a hardware-backed keychain.

Librespot is separate and optional for authentication. For local playback it
must be installed and separately authorised. The upstream device-discovery
fixes are already included in the branch.

### Build on a Sailfish SDK host

```sh
git clone --branch oauth-pkce https://github.com/RevMikeG/hutspot.git
cd hutspot
sfdk config target=SailfishOS-5.1.0.11-aarch64
sfdk build
```

Install the resulting Hutspot 0.6 RPM on the phone and open it as the ordinary
user. Test login, restart and token refresh, library browsing, existing Connect
devices, and separately Librespot when installed. If login fails, report whether
the browser returns to the Hutspot page and the app's error, not any URLs with
query strings, authorization codes or tokens.

The callback timeout is five minutes; an expired or invalid state is rejected.
No kernel changes are required. This experimental branch has not yet been
validated on physical Sailfish hardware.

### Host-side regression tests

On a host with Qt 5 development tools, QtTest and OpenSSL headers installed,
run `cd tests && qmake authenticationtest.pro && make && ./authenticationtest`.
The tests cover authorization URL parameters, state uniqueness, a fragmented
invalid callback, and a valid-state denied callback without contacting Spotify.
Port 8888 must be free. The test does not cover a successful live token exchange.


## 0.7 – Audiobooks & Podcasts

Open **Audiobooks & Podcasts** from the navigation menu or the Search page
pulley menu. Choose audiobooks, podcasts or episodes, and switch between your
saved library and catalog search. Open a book or podcast to see the chapter or
episode list; open an individual item to play or resume it. You can save and
remove books, shows and episodes using the current Spotify Library API.

Sign in again from Settings after upgrading to authorise
`user-read-playback-position`. Resume is shown only if Spotify supplies a
resume point for the item. Completed items start from the beginning.

Playback is requested using the returned episode/chapter URI, with the selected
Spotify Connect device and resume position. This is **experimental**, not a
new audio decoder: availability depends on your account, audiobook entitlement,
market, API tier, and the playback device. Librespot may not support audiobook
or podcast playback. If Spotify/Connect declines a playback request, the item's
pulley menu provides **Open in Spotify** as an explicit alternative. No
unofficial streaming endpoints or downloads are used.

The now-playing and cover display handle spoken-audio items without assuming
that they have an album or artist. Normal music browsing remains unchanged.

Test the JavaScript route and data-shape regressions without Spotify:
`node tests/spoken-audio.test.js`. Live API access and physical-device playback
still require testing on Sailfish.


## 0.8 – Experimental Spotify Soloist

This branch adds **Spotify Soloist** as an optional local playback engine with
start/stop controls in Settings and Devices. It uses the official Connect
receiver rather than librespot for playback, while preserving the existing
Web API interface, authentication, music browsing and spoken-audio features.
Librespot remains the default until you choose Soloist.

Follow [Soloist setup and updates](docs/soloist.md) for the official download,
private API key, compatibility check, user service and pairing. No Spotify
binary or API key is included. Soloist binaries expire after 90 days; install
a current official build when necessary.

Build on the SDK host:

```sh
git clone --branch soloist-playback https://github.com/RevMikeG/hutspot.git
cd hutspot
sfdk config target=SailfishOS-5.1.0.11-aarch64
sfdk build
```

This integration is experimental until native execution, pairing and audible
playback have been confirmed on a Jolla. In particular, check the downloaded
binary's glibc/runtime requirements before attempting setup.


### 0.8-2 spoken-audio corrections

The spoken-audio page has an explicit Back action and is no longer a saved app
root. Existing saved spoken-audio roots migrate to Search. Spotify Connect
device IDs are refreshed before remote spoken-audio play requests. On Jolla,
the optional official Soloist control interface can be used for episodes and
chapters rather than relying on the Web API's documented track playback.
See [local spoken-audio setup](docs/soloist.md#optional-local-spoken-audio-playback-08-2).
The new path requires on-device playback and resume testing.


### 0.8-3 – Soloist playback controls and Sailfish audio role

Local pause/resume, seek, skips and volume use the official Soloist control
interface; the local playback snapshot drives the current-item UI, including
spoken audio. Remote Connect devices still use the Web API. The setup script
sets the Sailfish media-role property; see the [audio policy instructions](docs/soloist.md#media-volume-and-transport-controls-08-3)
if hardware buttons still control the ringtone. Physical output levels require
handset testing.

