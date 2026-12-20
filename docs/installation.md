---
title: Installation
nav_order: 2
layout: default
---

# Installation

## Requirements

- A compatible Sailfish OS device.
- A Spotify Premium account.
- Spotify Web API access.
- An available Spotify Connect receiver or a compatible
  local Spotify Soloist installation.
- The `amber-qml-plugin-mpris` system package (an RPM runtime dependency).

## Installing an RPM

Obtain the appropriate RPM from the project repository
or build it using the Sailfish OS SDK.

Check your device architecture:

```sh
uname -m
```

Install the appropriate package, replacing the filename
with the downloaded RPM:

```sh
devel-su pkcon install-local hutspot-1.3.0-1.aarch64.rpm
```

## Upgrading

Install the new RPM over the existing installation.

Hutspot Solo retains the original technical identifiers:

- Package: hutspot
- Executable: hutspot
- Configuration namespace: /hutspot
- Qt settings: wdehoog/hutspot
- Soloist service: hutspot-soloist.service

The existing settings and receiver configuration do not
require migration for the current compatibility release.

Do not uninstall the existing application simply to upgrade.

## Building from source

On a host with the Sailfish OS SDK installed:

```sh
git clone --branch soloist-playback \
    https://github.com/RevMikeG/hutspot.git hutspot-soloist

cd hutspot-soloist

sfdk config target=SailfishOS-5.1.0.11-aarch64
sfdk build
```

Select the SDK target appropriate to your device.

The resulting RPM is available in the RPMS directory.

## First launch

1. Open Hutspot Solo.
2. Configure [Spotify authentication](authentication.md).
3. Select an available Spotify Connect device.
4. For playback on the phone, follow the
   [Soloist setup guide](soloist.md).

## Uninstalling

```sh
devel-su pkcon remove hutspot
```

The separately installed Soloist receiver and user-local
configuration may remain after uninstalling the application.
