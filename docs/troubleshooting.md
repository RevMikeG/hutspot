---
title: Troubleshooting
nav_order: 6
layout: default
---

# Troubleshooting

## Spotify login fails

Check the client ID and registered redirect URI.

The redirect URI must be:

`http://127.0.0.1:8888/`

Choose Save and sign in to obtain a fresh authorisation.

Check that the account is eligible for the registered Spotify application and that port 8888 is available. A personal Web API client ID must belong to an eligible account, and approved users must be listed in that registration.

See [Spotify authentication](authentication.md).

## Connection drops or sign-in expires

Switching between Wi-Fi and mobile data does not stop the receiver. If
Hutspot Solo loses its connection, wait for connectivity to return. The app
retries saved sign-in automatically; it never replays a failed playback or
library command on its own. If Spotify has revoked the grant or rejected the
client ID, open Settings and sign in again.

A timed-out request may have reached Spotify. Check the current playback or
library state before repeating a change.

## A Spotify API request is rejected

If Spotify reports that access is forbidden or that a quota has been
exceeded, check your Web API registration and granted permissions. Hutspot Solo respects Spotify's retry delay and temporarily blocks Web API
requests when it receives a rate-limit or quota response. Wait and retry
later. This does not bypass account or API restrictions. The independent
local receiver remains available where its local control interface works.

## Soloist does not start

Open Settings, then Soloist setup and updates.

Check:

- Whether the executable is installed.
- Whether a personal Soloist key is configured.
- Whether the build has expired.
- Whether the executable is compatible with Sailfish OS.
- Whether the receiver service is running.

Do not replace system libraries to run an incompatible
Soloist build.

See [Soloist setup and maintenance](soloist.md).

## Jolla does not appear in Devices

Ensure Soloist is running.

Pair the receiver using an official Spotify application
on the same network and the same Spotify account.

Reload the device list in Hutspot Solo.

Network discovery alone does not guarantee that Spotify
has registered a receiver as an available Connect device.

## Playback controls do not respond

Check that the intended receiver is selected.

For direct Soloist playback, check that local control
is enabled and the receiver is running.

If using a remote receiver, check its network connection
and Spotify availability.

## Spotify resume position unavailable

Check the playback-position permission in
Settings, then Spotify authentication.

Choose Save and sign in if a fresh permission grant
is required.

Spotify may not return resume metadata for every item.

Hutspot Solo preserves confirmed local listening progress
as a fallback. Local progress is not written back to
Spotify as resume metadata.

## Audiobook or podcast playback fails

Check account entitlement, regional availability,
API permissions and receiver support.

For local playback, ensure the Soloist control
interface is enabled.

Some content may be unavailable through third-party
Spotify applications.

Where available, Open in Spotify provides an alternative.

## Automatic chapter advancement stops

Check that Hutspot Solo remains running, local playback
is selected and the network connection is available.

Automatic advancement depends on confirmed natural
completion and accessible chapter metadata.

## Playlists or library items are missing

Spotify API restrictions can affect playlist visibility,
library access and catalogue results.

Check that the correct account is authenticated.

Use pagination controls to retrieve additional results.

## Audio output or volume problems

Check the selected receiver and Sailfish media volume.

The Soloist setup script configures the Sailfish media role.

Do not install obsolete standalone PulseAudio xpolicy
overrides from earlier development instructions.

## Reporting a problem

Use the Issues tab in the Hutspot Solo repository to report a problem.

Include:

- Hutspot Solo version.
- Sailfish OS version.
- Device model and architecture.
- Selected playback engine.
- Steps to reproduce the problem.
- Relevant error messages with credentials removed.

Never include API keys, OAuth tokens, authorisation codes
or unredacted service logs.

For removing app-local data or revoking access, see [privacy information](privacy.md).
