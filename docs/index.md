---
title: Introduction
nav_order: 1
layout: default
---

# Hutspot Solo

Hutspot Solo is an independent Spotify client for Sailfish OS,
developed from the original Hutspot project.

It supports music, podcasts and audiobooks through Spotify
Connect and the separately installed Spotify Soloist receiver.

## Features

- Music, podcast and audiobook search.
- Unified Spotify library.
- Playlist creation and management.
- Local and remote Spotify Connect playback.
- Spotify Soloist installation and maintenance.
- Playback controls, seeking, shuffle and repeat.
- Continue listening with Spotify resume metadata.
- Automatic audiobook chapter advancement.
- Persistent playback queue.
- Timed and end-of-item sleep timers.
- Docked mini-player and configurable navigation.
- Native media controls, active app cover and headphone routing.

A Spotify Premium account and appropriate API permissions
are required. Content availability depends on Spotify,
the account and the selected playback device.

Hutspot Solo does not download Spotify content for offline
playback and is not an official Spotify application.

## Documentation

- [Installation](installation.md)
- [Spotify authentication](authentication.md)
- [Using Hutspot Solo](usage.md)
- [Soloist setup and maintenance](soloist.md)
- [Troubleshooting](troubleshooting.md)

## Development

Source code and issue reporting:

https://github.com/RevMikeG/hutspot

The application is written primarily in QML, JavaScript
and C++, using the Sailfish OS SDK.

## Acknowledgements

Hutspot Solo builds upon the work of the original
[Hutspot project](https://github.com/sailfish-spotify/hutspot)
and its contributors.

Thanks to:

- Spotify for the Web API and Soloist.
- JMPerez for spotify-web-api-js.
- pipacs for O2.
- Nathan Osman for qmdnsengine.
- kimmoli for IconProvider and MultiItemPicker.
- leszek for DevicePixelRatioHack.
- The librespot contributors.
- dtcooper for raspotify.
- sfietkonstantin for Rust and Cargo work on OBS.
- All original Hutspot translators and contributors.

## Licence

Hutspot Solo retains the original MIT licence.
Third-party components retain their respective licences.

Spotify Soloist is distributed separately by Spotify
and is not included in Hutspot Solo.
