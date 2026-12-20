# Hutspot Solo

![Hutspot Solo launcher icon](icons/128x128/hutspot.png)

Hutspot Solo is an independent Spotify client for Sailfish OS,
developed from the original MIT-licensed
[Hutspot project](https://github.com/sailfish-spotify/hutspot).

Browse and play music, podcasts and audiobooks using
Spotify Connect or the separately installed official
Spotify Soloist receiver.

## Features

### Music and library

- Search albums, artists, playlists and tracks.
- Unified Spotify library.
- Liked songs and saved albums.
- Followed artists and recently played music.
- Playlist creation, editing and reordering.
- Library filtering, sorting and pagination.

### Podcasts and audiobooks

- Search podcasts, episodes and audiobooks.
- Saved books, followed shows and saved episodes.
- Recent podcast releases.
- Spotify-first resume metadata with local fallback.
- Continue listening.
- Automatic audiobook chapter advancement.
- Spoken-audio skip controls.
- Timed and end-of-item sleep timers.

### Playback

- Local Spotify Soloist playback.
- Remote Spotify Connect playback.
- Persistent account-specific playback queue.
- Playback position and seeking.
- Volume and transport controls.
- Docked mini-player and configurable navigation.
- Active app cover and native system media controls for local playback.
- Optional headphone-disconnect pausing and audio-output status.
- Background playback monitoring and network handover handling.

### Soloist maintenance

- In-app receiver setup.
- Official architecture-specific downloads.
- Build expiry checks and warnings.
- Compatibility checks and updates.
- Rollback to a compatible, unexpired build.
- Start and stop controls.

## Requirements

A Spotify Premium account, appropriate API permissions
and a compatible playback receiver are required.

Spotify controls catalogue availability, account
entitlements and API access.

Hutspot Solo does not provide offline Spotify downloads.
Playback speed adjustment is not currently supported.

## Installation

See the [installation guide](docs/installation.md).

For playback directly on a Sailfish OS phone, follow
the [Soloist setup guide](docs/soloist.md).

## Building

On a Sailfish OS SDK host:

```sh
git clone --branch soloist-playback \
    https://github.com/RevMikeG/hutspot.git hutspot-soloist

cd hutspot-soloist

sfdk config target=SailfishOS-5.1.0.11-aarch64
sfdk build
```

Select the appropriate SDK target for your device.

## Documentation

- [Introduction](docs/index.md)
- [Installation and building](docs/installation.md)
- [Spotify authentication](docs/authentication.md)
- [User guide](docs/usage.md)
- [Soloist setup and maintenance](docs/soloist.md)
- [Troubleshooting](docs/troubleshooting.md)

## Development and testing

The application uses QML, JavaScript and C++.

Host-side regression tests are available in the tests
directory.

JavaScript tests:

```sh
for test in tests/*.test.js; do
    node "$test" || exit 1
done
```

Python tests:

```sh
python3 tests/branding.test.py
python3 tests/maintenance-wiring.test.py
```

Installer and maintenance tests:

```sh
bash tests/soloist-setup.test.sh
bash tests/soloist-maintenance.test.sh
```

Authentication tests require Qt 5 development tools,
QtTest and OpenSSL development headers.

Live Spotify integration and playback also require
testing on a compatible Sailfish OS device.

## Compatibility

The Hutspot Solo name and launcher artwork retain
the original hutspot package identity, configuration
namespace and application settings.

Existing installations can be upgraded without
changing those identifiers.

## Issues and contributions

Please use the project's
[GitHub issue tracker](https://github.com/RevMikeG/hutspot/issues)
to report problems or suggest improvements.

Contributions and translations are welcome.

## Credits and licence

Hutspot Solo builds on the original Hutspot project
and the work of its contributors.

See the [acknowledgements](docs/index.md#acknowledgements)
and [MIT licence](LICENSE).

Third-party components retain their respective licences.

Spotify Soloist is distributed separately by Spotify.
No Spotify executable, personal API key or Spotify
content is included in this application.

Hutspot Solo is not an official Spotify application
and is not affiliated with or endorsed by Spotify.
