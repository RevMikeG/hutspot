---
title: Spotify authentication
nav_order: 3
layout: default
---

# Connect your Spotify account

Hutspot Solo uses Spotify's browser-based sign-in with PKCE. It does not ask
for your Spotify password or Web API client secret.

## Create a personal Web API registration

Spotify controls who may register and use Web API applications. For personal
use, obtain your own eligible registration:

1. Open the [Spotify developer dashboard](https://developer.spotify.com/dashboard).
2. Create a Web API application if your account is eligible.
3. Register this redirect URI exactly, including the final slash:

   `http://127.0.0.1:8888/`

4. Copy the client ID (not the client secret).
5. In Hutspot Solo, open Settings > Spotify authentication.
6. Enter the client ID and select Save and sign in.
7. Authorise the requested access through Spotify in the system browser.
8. Return to Hutspot Solo and check that the connection is successful.

Hutspot Solo no longer supplies a default Web API client ID. You must enter
your own eligible registration. Existing personal Client IDs are retained. The old shared Client ID
and its associated login are removed during migration.

## Access and permissions

Spotify's [access tiers](https://developer.spotify.com/personal/documentation/web-api/concepts/access-tiers)
determine which users and API features are available. A Personal-tier
registration is limited to its owner and approved users. It is not open
access for everyone, and Spotify may change its eligibility or API rules.

Hutspot Solo uses permissions for library and playlist management, search
and profile information, playback control, listening history and spoken-audio
resume metadata. Actual availability depends on your granted permissions,
account and Spotify's API.

The `user-read-playback-position` permission is needed for Spotify podcast
and audiobook resume information. If it is unavailable, sign in again.
Local progress is used when Spotify resume information cannot be obtained.

## Soloist uses a separate key

The Web API client ID is not the Soloist API key. To play on the phone, obtain
your own Soloist API key and follow [Soloist setup](soloist.md).

## Disconnect your account

In Settings > Spotify authentication, select **Disconnect Spotify account**.
Confirm only if you want to remove all Hutspot Solo's local listening
progress, managed queues, browsing and search history, and saved login.
The app closes. Reopen it and sign in again if you wish.

This does not delete your Spotify playlists or remove the separately
installed Soloist receiver. For revoking Spotify access and removing
receiver data, see [privacy information](privacy.md).
