---
title: Privacy
nav_order: 7
layout: default
---

# Privacy and your Spotify account

Hutspot Solo is a device-local client. It communicates with Spotify to sign
you in, retrieve your library and listening information, and control
playback. It discovers compatible receivers on your local network and
communicates with the selected receiver; legacy receiver discovery can
also be enabled in Settings.

Review this notice and the [terms of use](terms.md) before installing or
accepting the application. The information below describes how Hutspot Solo
uses and protects your data.

## Information used by the app

When you sign in, the app receives the Spotify access and refresh tokens it
needs to make requests on your behalf. It uses your Spotify account ID and
available profile, library, playback and listening information to display
the app and provide its features. It does not need your Spotify password or
Web API client secret.

Saved login information is kept in the phone's user-local application
settings, protected with owner-only file permissions. These settings are not
a dedicated encrypted credential vault. The app keeps local listening
progress, its managed queues, browsing and search history and selected
device settings on your phone. Library information is also held in memory
while the app is open.

Hutspot Solo does not include a separate analytics or telemetry service.
Spotify processes your requests under its own
[privacy policy](https://www.spotify.com/legal/privacy-policy/).
Album artwork is retrieved from Spotify-provided image addresses. The app
stores a local record identifying the accepted terms and privacy notice; no
acceptance record is sent to a separate server.

## Cookies and external websites

The native app does not set tracking or advertising cookies and does not
permit third-party tracking cookies within an embedded browser. Sign-in and
external links open in the phone's system browser, where Spotify, GitHub or
other sites may set their own cookies under their own privacy policies.
You can view and remove those cookies or restrict them in your browser's
privacy settings. Hutspot Solo does not receive those browser cookies.

## Local receiver

If you install Spotify Soloist, its executable, key, paired session, playback
data and cache are stored separately in your phone's user-local directories.
The app downloads official builds from Spotify. Your personal Soloist key
is saved in an owner-only file.

The optional Soloist control interface listens on the phone's loopback
address. Other processes on the phone may be able to use it. Enable it only
if you are comfortable with this limitation.

Hutspot Solo currently runs outside Sailfish's application sandbox to manage
the independently installed user service and local receiver. This is why
installation from a trusted source matters.

## Disconnect and remove local app data

Open Settings > Spotify authentication > Disconnect Spotify account.
Confirm the removal of app-local data. The app deletes its saved login,
local listening progress and managed queues (including locally stored data
from previous account connections), browsing and search history, and
selected receiver information, and closes. When reopened, it stays
disconnected until you explicitly sign in.

This does not remove Spotify library items, Spotify's own listening history
or data held by Spotify. You can revoke the registration's access separately
from [your Spotify account's Apps page](https://www.spotify.com/account/apps/).

Your separately installed Soloist receiver and its Spotify session are not
removed by disconnecting the Hutspot Solo Web API account. To remove that
receiver's stored data, first stop it in Settings > Soloist setup and updates.
Then remove its user service, executable and data only if you no longer want
to use it. **These commands permanently delete the local Soloist key, pairing
and cache.**

```sh
systemctl --user stop hutspot-soloist.service
rm -f ~/.config/systemd/user/hutspot-soloist.service
systemctl --user daemon-reload
rm -f ~/.local/bin/soloist ~/.local/bin/soloist.previous
rm -rf ~/.config/hutspot-soloist ~/.local/share/hutspot-soloist ~/.cache/hutspot-soloist
```

They do not delete your Spotify account. If you use a separate legacy
Librespot receiver, manage its credentials and session independently.

## Privacy questions

Manage disconnection and deletion directly on your device as described
above. For other privacy questions, use the repository's Issues tab to ask
for assistance or request a private contact route. Do not post personal
information or credentials in a public issue.

## Reporting a problem

If you choose to report an issue through the repository, your report is
handled by GitHub. Do not include your tokens, API keys, private account data,
callback URLs or unredacted logs.
