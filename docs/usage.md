---
title: User guide
nav_order: 4
layout: default
---

# Using Hutspot Solo

## Navigation

Use the main menu to access your library, search,
playback, devices and settings.

The docked player provides playback controls and a
hamburger navigation shortcut.

The full Playing page provides additional controls.

About is available through Settings.

## Your Library

Your Library provides access to:

- Playlists.
- Liked songs.
- Saved albums.
- Followed artists.
- Saved audiobooks.
- Followed podcasts.
- Saved podcast episodes.
- Recently played music.
- Recent episodes from followed podcasts.

Loaded items can be filtered and sorted.
Use the pagination controls to retrieve additional items.

Recent podcast releases are retrieved from followed shows.
This is a bounded discovery view, not a complete catalogue
of every new podcast episode.

## Search

Choose the appropriate content category:

- Music
- Audiobooks
- Podcasts

Music search supports albums, artists, playlists and tracks.
Podcast search also supports individual episodes.

Open a result to view its details and available actions.

## Playback

Select a receiver from Devices, or configure Soloist
for playback directly on your Sailfish OS phone.

The Playing page provides transport controls including
play, pause, previous, next, volume and seeking.

Tap or drag the progress bar to change playback position.

For playback on this phone, the main volume slider follows Sailfish's media volume, including changes made with the physical volume buttons. The Spotify receiver level is an independent gain control and remains unchanged when you use the phone buttons. If the native media-volume interface is unavailable, the slider is labelled as receiver volume instead. During a call, native media volume control is disabled. For remote Spotify Connect playback, the volume slider adjusts the selected receiver and not the phone.

Availability of shuffle, repeat and other controls depends
on the selected receiver and content.

### Native media controls

The active app cover displays the item, elapsed time and
progress, with play/pause and next actions. System media
controls expose the current local session by default.
Enable remote Connect control in Settings if desired.

Bluetooth and wired headphones use Sailfish's system
audio routing. By default, switching from headphones to
the phone speaker pauses local playback. Reconnecting
does not resume it automatically. This can be disabled
under Settings → Native media controls.

See [Soloist's native integration notes](soloist.md#native-media-integration-hutspot-solo-13)
for more details.

## Playlists

Hutspot Solo supports playlist creation, editing and
track management where Spotify permits it.

Editable playlists support moving items up, down,
to the beginning or to the end.

Some Spotify-curated or restricted playlists may not
be accessible through the current API.

Removing a track can remove all occurrences of its URI.
A confirmation explains this before the request is sent.

## Podcasts and audiobooks

Open a podcast or audiobook to view its episodes or chapters.

Playback normally resumes from the last known position.
Use Play from beginning to restart an item.

Spotify resume metadata takes priority, with a local
account-specific fallback when metadata is unavailable.

Spoken-audio controls include:

- Skip backwards 15 seconds.
- Skip forwards 30 seconds.
- Previous and next chapter or episode.
- Continue listening.
- Automatic audiobook chapter advancement.

Automatic chapter advancement requires Hutspot Solo
to remain running, a local receiver and available
Spotify metadata and entitlement.

Playback speed adjustment is not currently supported
by the documented Soloist control interface.

## Continue listening

Continue listening displays recent unfinished spoken
audio known to Hutspot Solo.

Available Spotify resume metadata is refreshed for
the twelve most recent locally known entries.

This is not a complete cross-device listening history.

## Playback queue

Hutspot Solo maintains its own playback queue.

Items can be added, moved, removed or selected to play next.

The managed queue is stored separately for each
Spotify account and survives application restarts.

It is independent of the receiver's own queue.
Hutspot Solo does not claim to rewrite the receiver queue.

## Sleep timer

The Playing page provides a sleep timer.

Choose a timed interval or, for supported local
spoken-audio playback, the end of the current item.

Hutspot Solo must remain running for these actions.

## Settings

Settings provides access to authentication, playback
engine selection, Soloist maintenance, navigation
preferences and application information.

Under Spotify authentication, you can change your client ID, sign in again,
disconnect your account and read privacy information. Disconnecting removes
local app listening progress, queues, browsing and search history; it does
not delete anything in your Spotify library.

For local receiver configuration, see [Soloist setup and maintenance](soloist.md).
For account controls, see [privacy information](privacy.md).
