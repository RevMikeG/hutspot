---
title: Installation
nav_order: 2
layout: default
---

# Install Hutspot Solo

## Before you begin

Read the [terms of use](terms.md) and [privacy information](privacy.md)
before installing. The app displays both documents locally when it first
opens; acceptance is required before sign-in or receiver management.

You need a compatible Sailfish OS phone, an internet connection, a Spotify
Premium account and appropriate Spotify Web API access. To play on the phone,
you will also need a compatible Soloist receiver and personal Soloist API key.

Hutspot Solo uses Sailfish's Amber MPRIS media integration, curl and the libatomic runtime required by Soloist. The RPM declares these dependencies. Available packages and receiver compatibility can vary by Sailfish OS version and architecture.

## Guided setup

On a new installation, follow the guided setup to sign in, optionally install Soloist, and choose a listening device. You can reopen it in Settings. Existing signed-in installations retain their settings, and a local receiver is not required for remote Spotify Connect control.

## Install an RPM

When an RPM for your device is available, download it from the repository's
Releases tab. Choose the package matching your phone's architecture:

- `aarch64`: 64-bit ARM Sailfish OS devices.
- `armv7hl`: 32-bit ARM Sailfish OS devices.
- `i486`: 32-bit x86 Sailfish OS targets; useful for remote Spotify Connect
  control. No official Soloist receiver is available for 32-bit x86, so
  Soloist local playback is not available on this architecture.

Local Soloist playback on ARM also depends on compatible system libraries and
audio support. See [Spotify’s available receiver builds](https://developer.spotify.com/personal/documentation/soloist/reference/downloads-and-updates).

These RPMs are for direct installation, not a Jolla Store listing.
From the phone's terminal, you can check the architecture with:

```sh
uname -m
```

Open the downloaded RPM from the file manager to install it, or use the
terminal from the directory containing it. For example:

```sh
devel-su pkcon install-local hutspot-1.6.4-3.aarch64.rpm
```

Use the actual filename of your downloaded package. If you downloaded all three release RPMs and the supplied SHA256SUMS file, run `sha256sum -c SHA256SUMS` from their directory to verify the files before installation. If installation is blocked
by Sailfish security settings, consult the device's instructions for installing
third-party RPMs.

## Update an existing installation

Install the new RPM over the existing one. There is no need to uninstall
Hutspot or Hutspot Solo first. Your app settings, saved login, local queue,
listening progress and separately installed Soloist receiver are retained.

If changing download sources or package repositories, install the replacement RPM over the existing `hutspot` package. Avoid removing the app and its user data first. If you have reinstalled, check whether the existing receiver is still configured in Settings > Soloist setup and updates. Start it and reload Devices before attempting to pair again. Pair again only if the receiver no longer has a valid Spotify session.

## First launch

1. Open Hutspot Solo from the app grid and review the terms and privacy notice.
   Accept to continue; declining closes the app without changing your settings.
2. In Settings, enter your own eligible Web API client ID.
3. Select Save and sign in and complete the browser authorisation.
4. Return to the app and select Devices to choose a Spotify Connect receiver.
5. To play on the phone itself, select Spotify Soloist under Playback engine
   and follow the [Soloist setup guide](soloist.md).

See [Spotify authentication](authentication.md) for the exact redirect address
and information about access restrictions.

## If you want to build from source

If a suitable RPM is not available, use the Sailfish OS SDK on a development
computer. Copy the repository's clone URL from its Code menu, clone its
default branch, and open the project directory. For a 64-bit ARM phone,
for example:

```sh
sfdk config target=SailfishOS-5.1.0.11-aarch64
sfdk build
```

Select the SDK target appropriate to your device. The RPM is created under
the RPMS directory.

## Remove Hutspot Solo

Before uninstalling, use Settings > Spotify authentication > Disconnect
Spotify account to remove saved app-local personal data.

Remove the application through Sailfish's app manager, or run:

```sh
devel-su pkcon remove hutspot
```

The separately installed Soloist receiver, its key and its user-local data
are managed independently. See [privacy information](privacy.md) for how to
disconnect both.
