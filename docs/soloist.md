---
title: Soloist setup and maintenance
nav_order: 5
layout: default
---

# Spotify Soloist

Soloist is Spotify's own headless Connect playback engine.

Hutspot Solo manages a separately installed Soloist
receiver and uses its official control interface.

No Spotify executable or personal API key is bundled
with the application.

## Requirements

- Spotify Premium.
- A personal Spotify Soloist API key.
- A compatible official Soloist executable.
- Sailfish OS with systemd user services.

Sailfish OS is not a documented supported Soloist platform.
Compatibility depends on the device architecture and
available system libraries.

Do not replace the handset's glibc or kernel.

## In-app installation

1. Obtain a personal Soloist API key from the
   [Spotify developer dashboard](https://developer.spotify.com/dashboard).
2. Open Hutspot Solo.
3. Open Settings, then Soloist setup and updates.
4. Enter your personal Soloist key.
5. Download and install the official receiver.
6. Enable local control if you accept its limitations.
7. Start Soloist.
8. Pair using an official Spotify application if necessary.

The receiver is downloaded directly from Spotify.

The Soloist key is separate from the Spotify Web API
client ID used to authenticate Hutspot Solo.

## Pairing and playback

Select Jolla (Soloist) in an official Spotify application
on the same local network and begin playback.

In Hutspot Solo, select the Soloist playback engine.

Open Devices and reload the device list if necessary.

Select Jolla (Soloist) as the current receiver.

The Manage local playback option allows Hutspot Solo
to manage the selected local playback service.

## Local control

The optional local control interface provides direct
playback control for music, podcast episodes and
audiobook chapters.

It binds to the loopback address 127.0.0.1 using
a dynamic port, not to the wider local network.

The official Soloist local interface does not authenticate
local clients. Other local processes may therefore
be able to control playback.

Enable this feature only if you accept that limitation.

## Updates and expiry

Spotify Soloist builds expire 90 days after build time.

Hutspot Solo checks the installed build timestamp
and warns when 30 days or fewer remain.

To update:

1. Open Settings, then Soloist setup and updates.
2. Stop Soloist.
3. Choose Download and update.
4. Allow the compatibility check to complete.
5. Start Soloist again.

The existing key, receiver identity and paired session
are preserved.

A previous compatible, unexpired build can be restored
if an update causes problems.

The expiry restriction is not bypassed.

## Manual installation

Official information:

- [Getting started](https://developer.spotify.com/personal/documentation/soloist/tutorials/getting-started)
- [Downloads and updates](https://developer.spotify.com/personal/documentation/soloist/reference/downloads-and-updates)

Download and extract the appropriate official archive.

Check that the executable runs:

```sh
./soloist --version
```

From a checkout of the Hutspot Solo repository, run:

```sh
sh scripts/setup-soloist.sh /path/to/soloist
```

Run the installer as the ordinary user, not root.

To explicitly enable local control for an existing
installation:

```sh
sh scripts/setup-soloist.sh \
    "$HOME/.local/bin/soloist" --local-control
```

Use --no-local-control to disable it.

## Service management

The receiver uses the following systemd user service:

```sh
systemctl --user start hutspot-soloist.service
systemctl --user is-active hutspot-soloist.service
systemctl --user stop hutspot-soloist.service
```

The managed Soloist and Librespot services should not
run concurrently.

## Security

The installer stores the personal key in an owner-only
environment file.

Soloist itself requires the key as a command-line
argument, so process listings and service diagnostics
may expose it.

Never publish raw process listings, service logs,
API keys or screenshots containing credentials.

## Legacy Librespot support

Existing Librespot installations remain an alternative
playback engine where supported.

Librespot is maintained separately:

https://github.com/librespot-org/librespot

Spoken-audio support and playback capabilities may differ
from those available through Soloist.

## Native media integration (Hutspot Solo 1.3)

Pair wired or Bluetooth headphones in Sailfish's system settings; Soloist
uses the phone's normal audio output. Under Hutspot Solo Settings → Native
media controls, system media controls and headphone-disconnect pausing are
enabled by default. Remote Spotify Connect control from system media surfaces
is off by default, so another device does not take over your phone's headset
buttons. The current output is shown in Settings and on the local Playing page.
If the route manager has not yet reported a route, the label says it is unknown.

Suggested on-device acceptance tests:

1. Play a track, then a podcast and audiobook chapter. Minimise the app and
   check the cover's title, creator/book, elapsed time, play/pause and next.
   Check the same metadata and controls on supported system media surfaces.
2. Pair Bluetooth headphones. Test play/pause, next/previous, and the phone's
   hardware volume buttons. Check that audio follows Sailfish's selected
   output. Disconnect the headphones while playing; local playback should
   pause when the output switches back to speaker. Reconnect and verify that
   playback stays paused until you explicitly resume. Repeat with wired
   headphones where available.
3. With an active local chapter or episode, test system seek where supported.
   A stale track ID must never seek a new item, and the confirmed playhead
   should agree with the full Playing page.
4. Test an incoming call or another audio-focus interruption. Playback should
   pause rather than automatically resume on release.
5. Lock/minimise the phone, and test timed/end-of-item sleep, queue and
   audiobook advancement while Hutspot Solo is running. Switch Wi-Fi to
   cellular; the app should not exit or deliberately stop Soloist.
   Audio can still interrupt if the receiver loses network connectivity.
6. Select a remote Connect device. The app and its cover still control that
   device; system media transport only targets it if the remote option is
   enabled. Removing local headphones must not pause the selected remote device.

Native media controls require `amber-qml-plugin-mpris`, included as an RPM
runtime dependency. The separate Soloist systemd service can continue playing
after Hutspot Solo exits; the app cover, media-session bridge, managed queue,
sleep timer and chapter sequencing require the app process to be running.
Actual system media surfaces, audio-focus and route signals depend on the
Sailfish OS version and connected equipment.
