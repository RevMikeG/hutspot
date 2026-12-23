# What's new in Hutspot Solo

## 1.6.5-1

- Removed the bundled Spotify Web API Client ID.
- Users must supply their own Spotify Client ID.
- Retired the previous shared authentication registration.
- Existing personal Client IDs and Soloist API keys are preserved.
- No changes to playback functionality.


## 1.6.4 — 22 December 2026

- Start compatible audiobooks as native Soloist collections, following the receiver’s chapter queue to the saved chapter before restoring the Spotify resume position. Fall back to individual chapter playback when the receiver cannot confirm the requested chapter.
- Play all Liked Songs, shuffle the collection, or start from a selected liked song. Load the full collection before requesting playback.
- Use matching Spotify catalogue details when the receiver omits artist metadata.
- Clarify installation and receiver pairing during updates.

## 1.6.3 — 22 December 2026

- Preserve the previous receiver executable and service configuration if setup or reconfiguration fails.
- Retain saved credentials for installation retries, and require the receiver to be stopped before making changes.
- Strengthen package and architecture validation for release builds.
- Retain the playback, library and discovery features of the 1.6 series.

## 1.6.2 — 21 December 2026

- Home brings together recent music, liked songs, playlists and unfinished audiobooks and podcasts, with shortcuts to their full library sections.
- Filter and sort loaded music search results without repeating network searches.
- Reuse recently retrieved music catalogue metadata in memory and share appropriately sized artwork thumbnails.
- Provide clearer discovery, category and recommendation feedback when Spotify denies access or requests fail, with explicit reload and pagination controls.

## 1.6.1 — 21 December 2026

### Maintenance update (1.6.1-5)

- Save the personal Soloist API key before installing, independently of the systemd service.
- Offer installation or repair when the receiver executable or managed service file is missing, retaining saved credentials and pairing data.

### Maintenance update (1.6.1-4)

- Preserve an existing Spotify audiobook context when resuming a chapter and finish the book before consuming the Hutspot Solo queue.
- Handle Spotify's automatic transition to a previously listened-to item at an audiobook chapter boundary.
- Recognise a confirmed alternate Connect identity for the same local Soloist playback and keep music and volume controls local.

### Maintenance update (1.6.1-3)

- Follow audiobook chapters on compatible selected Connect receivers as well as Soloist, including when a receiver starts unrelated audio at the chapter boundary.
- Show the locally managed Soloist receiver separately from Spotify Connect devices, with clearer selection and volume status.

### Maintenance update (1.6.1-2)

- Restore audiobook listings when Spotify represents a book as a show, and exclude verified book identities from podcast listings.
- Recognise successful playback commands even when the acknowledgement has no JSON body.
- Start a requested playlist before enabling shuffle, and wait for the selected receiver to confirm music playback.
- Prevent music commands from falling back to a different active device when the local receiver has no known Connect identifier.

### Original features

- Separate audiobooks from podcasts, including mixed library results.
- Improve natural chapter completion and find the next chapter when a chapter's position in the book is missing.
- Show book-level progress, filter and order loaded podcast episodes, and check a bounded selection of saved content for Spotify resume positions.
- Configure backward and forward skip intervals and optionally continue podcast episodes automatically.
- Use verified local Soloist activation and prevent local volume commands from being sent to another Spotify Connect device.

## 1.6.0 — 21 December 2026

- Guided setup for new installations, with Spotify sign-in, optional Soloist installation and receiver selection.
- Show the actual Soloist receiver volume and link the physical volume buttons to it using Sailfish's foreground volume-key permission, with relative media-volume observation during background playback. Keep remote device volume separate.
- Prefer higher-resolution artwork where available, and recognise active speaker, wired headphone and Bluetooth audio routes using Sailfish's route flags.
- Refresh the read-only receiver queue automatically while viewing it, with the selected receiver and current item identified.
- Recover changed device identifiers conservatively without automatically transferring or starting playback.

## 1.5.2 — 21 December 2026

- Install the GCC atomic runtime library required by compatible Soloist builds, and provide a clear error if it is missing.
- Distinguish a network-discovered receiver from one registered with Spotify. Explain how to pair through the official Spotify app.
- Activate the local receiver directly when local control is enabled. Confirm activation before changing the selected receiver.
- Allow enabling or disabling optional local controls after setup, while retaining the API key and pairing data.
- Document the correct command for checking the managed receiver's status.

## 1.5.1 — 20 December 2026

- Clarified the Spotify-specific terms of use, including users' account and access responsibilities, and made the independent software's own-risk and liability disclaimer explicit. The application remains under the MIT licence.
- No changes to playback, sign-in, stored settings or privacy information. The revised notice is displayed on first launch after updating.

## 1.5.0 — 20 December 2026

The first full release of Hutspot Solo brings native Spotify listening to Sailfish OS, building on the original Hutspot project.

- Music, podcasts and audiobooks through a separately installed Spotify Soloist receiver, or remote playback through Spotify Connect.
- Unified library, playlist creation and editing, search by content type, saved items and recent listening.
- Continue from Spotify's saved podcast and audiobook position, with local fallback and automatic chapter advancement.
- Spoken-audio skip controls, persistent listening queue and sleep timers.
- Full player, docked controls, hamburger navigation, active cover and native Sailfish media integration, including compatible Bluetooth headphones.
- In-app receiver setup, expiry reminders, compatible updates and rollback.
- Network handover and saved sign-in recovery, first-launch terms acceptance, offline privacy information and account disconnection.
- Updated launcher icons and documentation; the Spotify Soloist playback engine label no longer includes “experimental”.

This release retains the existing package name and application data paths for in-place upgrades. Soloist itself is distributed separately by Spotify. Each user needs their own eligible Spotify API access and appropriate receiver credentials. Local playback depends on device compatibility.

See [installation](docs/installation.md), [authentication](docs/authentication.md) and [Soloist setup](docs/soloist.md) for requirements and instructions.

## 1.4.1

- Review and accept the terms of use before Spotify or the local receiver
  starts. Read the terms and privacy notice offline from Settings at any time.
  Acceptance is remembered until either document changes.
- Terms and privacy paragraphs wrap naturally to fit the screen.

- Recover saved sign-in automatically after temporary connection failures,
  without asking for a new login unless Spotify rejects the saved grant.
- Respect Spotify's retry delay and time out unresponsive requests without
  automatically replaying playback or library changes.
- Leave playback receivers running when switching between Wi-Fi and mobile data.
- Clearer offline and authentication status; expiry reminders at 30 and seven
  days and when the installed Soloist build expires.
- Improved protection of the current receiver and backup during failed downloads.

## 1.4.0

- Clearer first-time sign-in instructions and access requirements.
- Account disconnection with removal of app-local listening and browsing data.
- Privacy information available in Settings.
- Safer diagnostic logging and updated translation catalogues.
- Improved installation information and package metadata.

## 1.3.0

- Native Sailfish media controls, including current track, podcast or chapter
  information and supported seeking controls.
- Improved active app cover with elapsed time, play/pause and next.
- Optional pausing when headphones disconnect.
- Audio-output information, audio-focus handling and improved background
  playback monitoring.

## 1.2.0

- Your Library brings together playlists, liked songs, albums, artists,
  audiobooks, followed shows and saved podcast episodes.
- Recent podcast releases and recently played music.
- Library filtering, sorting and pagination.
- Improved playlist management and Spotify library integration.

## 1.1.0

- Spoken-audio skip controls and chapter or episode navigation.
- Persistent account-specific playback queue.
- Timed and end-of-item sleep timers.

## 1.0.0

- Hutspot Solo launcher name and icon.
- Compatibility with existing Hutspot installations.
- Improved playback seeking and position tracking.

## 0.9.x

- Spotify-first podcast and audiobook resume information.
- Automatic audiobook chapter advancement.
- Docked mini-player and hamburger navigation.

## 0.8.x

- Spotify Soloist integration and in-app receiver maintenance.
- Playlist management and local device identification.
