---
title: Soloist setup and maintenance
nav_order: 5
layout: default
---

# Spotify Soloist

Soloist is Spotify's own headless Connect playback engine.

Hutspot Solo manages a separately installed Soloist
receiver and uses its official control interface. See [Spotify Soloist](https://developer.spotify.com/personal/documentation/soloist) for the official access and distribution requirements.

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
4. Enter your personal Soloist key and select **Save API key**.
5. Enable local playback controls if you accept their limitations.
6. Choose **Download and install**. Your saved key is retained if the download fails, so you can retry without re-entering it.
7. Start Soloist.
8. For first-time setup, pair using an official Spotify application on the same Wi-Fi network and start playing a track.

The receiver is downloaded directly from Spotify. Use only official builds, and never share your personal Soloist API key or redistribute the executable.

The Soloist key is separate from the Spotify Web API
client ID used to authenticate Hutspot Solo.

## Pairing and playback

Keep Soloist running and select Jolla (Soloist) in an official Spotify application on another device on the same local network, signed into the same Spotify account used in Hutspot Solo. Start playing a track to establish the Connect session.

In Hutspot Solo, select the Soloist playback engine. Open Devices and pull down to reload. A receiver visible only through network discovery has not necessarily registered with Spotify. If local controls are enabled, use **Activate local Soloist** to select the receiver directly; Hutspot Solo confirms activation before changing the current device. Alternatively, long-press the Spotify-registered device and select **Set as Current**.

Pairing is normally needed only once. The saved Connect session is retained across normal restarts and compatible updates.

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

Enable this feature only if you accept that limitation. You can change this preference after installation under Settings → Soloist setup and updates. Stop the receiver before applying the change, then start it again. This retains your existing key and pairing data.

## Updates and expiry

Spotify Soloist builds expire 90 days after build time.

Hutspot Solo checks the installed build timestamp
and warns at 30 days, seven days, and expiry while the app is open.
A build marked expired is not started intentionally. If an update fails or
no newer build is available, the current installation is retained.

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

Stop the managed receiver in Settings before installing or reconfiguring it. From a checkout of the Hutspot Solo repository, run:

```sh
sh scripts/setup-soloist.sh /path/to/soloist
```

Run the installer as the ordinary user, not root. It leaves the receiver stopped so you can start it when ready. If setup cannot reload the service, it attempts to restore the previous executable and configuration while retaining your saved API key for a retry.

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

For detailed receiver status while it is running, specify Hutspot Solo's managed data directory:

```sh
"$HOME/.local/bin/soloist" ctl status --data-dir "$HOME/.local/share/hutspot-soloist"
```

Without `--data-dir`, Soloist's CLI checks its own default directory rather than the one used by Hutspot Solo. Status can show whether the receiver is logged in and active. Remove personal account details before sharing diagnostic output. Never share API keys.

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

While playback is active, minimise the app to see the item title, elapsed time
and cover controls. If your headphones or Sailfish media controls support
play, pause, previous and next, they can control the selected local receiver.
Incoming calls and other audio-focus interruptions can pause local playback.
Playback does not resume automatically after an interruption.

If the network changes, Hutspot Solo leaves Soloist running instead of
deliberately stopping it. Audio still needs an available network connection.

The managed listening queue, sleep timer, system media controls and automatic
audiobook sequencing require Hutspot Solo to remain running. If the app is
configured to manage the receiver, closing it can stop the receiver.
