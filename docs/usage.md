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

## Home

Home brings together recently played music, liked songs, playlists and unfinished audiobooks and podcasts from this phone. Select a track to play it on your selected receiver, open a playlist or spoken item, or select View all for the full library section.

Pull down and choose Reload to retrieve updated results. Some sections depend on Spotify's available Web API features. An unavailable section does not prevent you from using the others.

New installations open Home after setup. Existing installations keep their previous navigation preference; choose Home from the main menu to use it.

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

In **Liked songs**, use **Play all** or **Shuffle play** (also available on Home). Tapping a liked track plays from that track in the saved collection's default order. Playback uses all accessible, playable saved tracks rather than only the visible page or filter. Spotify must accept the requested track list on the selected receiver; if it rejects the list, Hutspot Solo reports the error. No new playlist is created.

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

After a music search, filter the loaded results by words from the title, artist, album or playlist owner. Sort by Spotify relevance or name. Select Load more to include additional results; the filter applies only to items already loaded.

Open a result to view its details and available actions. If a feature is not available to your Spotify account or developer application, the page explains the restriction rather than displaying an unexplained empty list.

## Playback

Select a receiver from Devices, or configure Soloist
for playback directly on your Sailfish OS phone.

The Playing page provides transport controls including
play, pause, previous, next, volume and seeking.

Tap or drag the progress bar to change playback position.

For Soloist playback on this phone, the playback slider shows the receiver's actual volume. When Hutspot Solo has foreground volume-key permission, the phone's volume buttons adjust the receiver directly. While Sailfish owns the buttons, changes in its media volume can adjust the receiver relatively during playback. These controls do not change the phone's call or ringtone volume. Remote Spotify Connect playback retains separate receiver controls.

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

Automatic chapter advancement requires Hutspot Solo to remain running, a compatible active receiver, and available Spotify metadata and entitlement. On a separate Connect device, start the chapter through Hutspot Solo so the app can follow the book on that receiver.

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

## Spoken-audio progress and controls

The audiobook page shows confirmed chapter completion and, when all chapter lengths are loaded, listening progress and remaining time. Unknown resume positions are not treated as confirmed progress. Use Load remaining chapters for longer books. Podcast episode filters and ordering apply to the results already loaded; use Load more to check additional episodes. Continue listening checks recent items on Jolla and can also check a limited selection of saved audiobooks and podcasts for Spotify resume information. In Settings, choose skip intervals and optionally enable automatic podcast continuation and its direction. When playing on Soloist, Hutspot Solo tries to start the audiobook as a collection so the receiver can queue and advance its chapters. If the collection opens on an earlier chapter, Hutspot Solo uses the confirmed queue to move to the requested chapter before restoring its listening position. If the receiver cannot open the requested chapter in that collection, Hutspot Solo falls back to individual chapter playback and manages continuation after a confirmed natural end. Pausing or changing receiver cancels pending continuation; on Soloist, an end-of-item sleep timer takes priority. Automatically advancing audiobook chapters takes priority over the Hutspot Solo queue until the book finishes. Use Play next now to interrupt intentionally.

For playback through Soloist, open Devices and tap Hutspot Solo — this phone. The Spotify Connect devices section lists other receivers, including a separate Spotify app on the same phone if it is not the same verified playback session. A confirmed alias of Soloist is shown only under This phone. Tap a receiver to select it. Its playback volume and the physical volume buttons use the local receiver. Other devices are listed separately when Spotify reports them; devices that do not support remote volume commands cannot be adjusted with the Connect slider.
