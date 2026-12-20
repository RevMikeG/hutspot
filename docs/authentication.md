---
title: Spotify authentication
nav_order: 3
layout: default
---

# Spotify authentication

Hutspot Solo uses Spotify OAuth Authorization Code
with PKCE (S256) through the system browser.

No Spotify client secret is required.

## Personal Web API registration

If the default application registration does not work:

1. Visit the [Spotify developer dashboard](https://developer.spotify.com/dashboard).
2. Create a personal Web API application if eligible.
3. Register the following redirect URI exactly:

   `http://127.0.0.1:8888/`

4. Copy the application client ID.
5. Open Settings, then Spotify authentication.
6. Enter the client ID and choose Save and sign in.
7. Complete Spotify's browser authorisation.
8. Return to Hutspot Solo.

The browser callback confirms receipt of the authorisation
response. Hutspot Solo reports the token exchange outcome.

## Permissions

Available functionality depends on the permissions granted
by Spotify and the application's API access tier.

The user-read-playback-position permission is required
for Spotify podcast and audiobook resume metadata.

If this permission is missing, choose Save and sign in
to obtain a fresh authorisation rather than simply
refreshing the existing token.

## Soloist authentication

The Soloist API key is separate from the Web API client ID
and OAuth tokens.

Configure it through Settings, under Soloist setup and updates.

See [Soloist setup and maintenance](soloist.md).

## Security

- Never share access tokens, refresh tokens or API keys.
- Never publish callback URLs containing authorisation codes.
- OAuth tokens are stored in owner-only user-local settings.
- The OAuth callback validates state and expires after
  five minutes.
- Spotify controls account eligibility and API restrictions.
