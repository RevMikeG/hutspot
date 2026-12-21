# Hutspot Solo

![Hutspot Solo launcher icon](icons/128x128/hutspot.png)

Hutspot Solo is an independent, native Sailfish OS client for Spotify.
Listen to music, podcasts and audiobooks on your phone with Spotify Soloist,
or control playback on a Spotify Connect device.

## Release

Hutspot Solo 1.6.1 improves audiobook chapter continuation, book progress and podcast browsing, adds configurable spoken-audio skip intervals and optional automatic podcast continuation, and separates local and remote volume controls. Install the RPM matching your device from the Releases tab. See the [installation guide](docs/installation.md) for architecture-specific requirements and the [release notes](CHANGELOG.md) for the full feature summary.

See the [development roadmap](docs/roadmap.md) for planned improvements in the 1.6 series.

## Screenshots

| Playing | New releases | Playlists | Audiobooks & podcasts |
| :---: | :---: | :---: | :---: |
| [<img src="screenshots/playing.webp" width="200" alt="Playing screen">](screenshots/playing.webp) | [<img src="screenshots/new-releases.webp" width="200" alt="New releases">](screenshots/new-releases.webp) | [<img src="screenshots/playlists.webp" width="200" alt="My Playlists">](screenshots/playlists.webp) | [<img src="screenshots/audiobooks-podcasts.webp" width="200" alt="Audiobook search">](screenshots/audiobooks-podcasts.webp) |

| Main menu | Devices | Active app cover | Settings |
| :---: | :---: | :---: | :---: |
| [<img src="screenshots/main-menu.webp" width="200" alt="Main menu">](screenshots/main-menu.webp) | [<img src="screenshots/devices.webp" width="200" alt="Spotify Connect devices">](screenshots/devices.webp) | [<img src="screenshots/app-cover.webp" width="200" alt="Sailfish active app cover">](screenshots/app-cover.webp) | [<img src="screenshots/settings.webp" width="200" alt="Soloist and media settings">](screenshots/settings.webp) |

Personal playlist-owner and device names have been anonymised in the screenshots.

## Features

- Search for tracks, albums, artists, playlists, podcasts and audiobooks.
- Browse Your Library, liked songs, saved albums, followed artists, saved
  books, podcast subscriptions and recently played music.
- Create, edit and reorder playlists where Spotify permits it.
- Continue podcasts and audiobooks from your Spotify listening position,
  with local progress as a fallback.
- Automatically advance audiobook chapters.
- Skip backwards 15 seconds or forwards 30 seconds in spoken audio.
- Manage a persistent listening queue and set a timed or end-of-item sleep timer.
- Control playback from the full player, docked mini-player, app cover,
  compatible headphones and Sailfish system media controls.
- Manage Soloist installation, build expiry, updates and rollback within the app.

## What you need

- A compatible Sailfish OS phone and network connection.
- A Spotify Premium account and appropriate Spotify Web API access.
- Your own eligible Spotify Web API client ID for personal use.
- A Spotify Connect receiver, or a separately installed compatible Spotify
  Soloist build and your own Soloist API key for playback on the phone.

Spotify controls API access, catalogue availability and account entitlements.
This is a personal-use application, not a shared Spotify integration or a
Spotify-authorised public streaming service. Each user needs their own
eligible access and must follow Spotify's current [access tiers](https://developer.spotify.com/personal/documentation/web-api/concepts/access-tiers)
and [Soloist requirements](https://developer.spotify.com/personal/documentation/soloist).
Hutspot Solo does not provide offline downloads or playback speed adjustment.

## Getting started

1. Read the [terms of use](docs/terms.md) and [privacy information](docs/privacy.md),
   then follow the [installation guide](docs/installation.md) to install the RPM.
2. Open Hutspot Solo, review and accept the terms, and follow the [Spotify sign-in instructions](docs/authentication.md).
3. To listen on your phone, use [Soloist setup and updates](docs/soloist.md).
   Alternatively, choose another receiver in Devices.
4. Use Your Library or Search to find something to play.

For supported architectures, dependencies and upgrade instructions, see the
[installation guide](docs/installation.md).

## Help

- [Using Hutspot Solo](docs/usage.md)
- [Spotify authentication](docs/authentication.md)
- [Soloist setup and maintenance](docs/soloist.md)
- [Troubleshooting](docs/troubleshooting.md)
- [Privacy and account disconnection](docs/privacy.md)
- [Terms of use](docs/terms.md)
- [What's new](CHANGELOG.md)

If you encounter a problem, use the Issues tab in this repository. Include
your device model, Sailfish OS and Hutspot Solo versions, and a description
of what happened. Do not include API keys, tokens or private logs.

## About

Hutspot Solo builds on the original
[Hutspot project](https://github.com/sailfish-spotify/hutspot) and its
contributors. It is free open-source software under the
[MIT licence](LICENSE); [third-party notices](THIRD_PARTY_NOTICES.txt) apply
to the included components.

Hutspot Solo is not affiliated with or endorsed by Spotify. Spotify Soloist
is distributed separately by Spotify. No Spotify executable, personal
API key or Spotify content is bundled with Hutspot Solo.
