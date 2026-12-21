# NOTICE:
#
# Application name defined in TARGET has a corresponding QML filename.
# If name defined in TARGET is changed, the following needs to be done
# to match new name:
#   - corresponding QML filename must be changed
#   - desktop icon filename must be changed
#   - desktop filename must be changed
#   - icon definition filename in desktop file must be changed
#   - translation filenames have to be changed

# Keep the compatibility application ID. The launcher and UI are Hutspot Solo.
TARGET = hutspot

CONFIG += sailfishapp
QT += network dbus

SOURCES += \
    src/spotify.cpp \
    src/userterms.cpp \
    src/hutspot.cpp \
    src/soloistmaintenance.cpp \
    src/phonevolume.cpp \
    src/qdeclarativeprocess.cpp \
    src/qmdnsengine/abstractserver.cpp \
    src/qmdnsengine/bitmap.cpp \
    src/qmdnsengine/browser.cpp \
    src/qmdnsengine/cache.cpp \
    src/qmdnsengine/dns.cpp \
    src/qmdnsengine/hostname.cpp \
    src/qmdnsengine/mdns.cpp \
    src/qmdnsengine/message.cpp \
    src/qmdnsengine/prober.cpp \
    src/qmdnsengine/provider.cpp \
    src/qmdnsengine/query.cpp \
    src/qmdnsengine/record.cpp \
    src/qmdnsengine/resolver.cpp \
    src/qmdnsengine/server.cpp \
    src/qmdnsengine/service.cpp \
    src/spmdns.cpp \
    src/connect/spconnect.cpp \
    src/connect/connectmdnsservice.cpp \
    src/systemutil.cpp
    
DISTFILES += \
    qml/cover/CoverPage.qml \
    translations/*.ts \
    qml/pages/Search.qml \
    qml/pages/Terms.qml \
    qml/pages/Home.qml \
    qml/pages/GuidedSetup.qml \
    qml/TermsGate.qml \
    qml/pages/SpokenAudio.qml \
    qml/SpokenAudio.js \
    qml/ListeningState.js \
    qml/LibraryState.js \
    qml/NativePlayback.js \
    qml/components/ListeningController.qml \
    qml/pages/ContinueListening.qml \
    qml/pages/PlaybackQueue.qml \
    qml/pages/SleepTimer.qml \
    qml/SearchCategory.js \
    qml/SoloistState.js \
    qml/components/SearchResultListItem.qml \
    qml/pages/MyStuff.qml \
    qml/pages/Album.qml \
    qml/pages/Playlist.qml \
    qml/pages/Playlists.qml \
    qml/pages/SoloistMaintenance.qml \
    qml/pages/Artist.qml \
    icons/86x86/hutspot.png \
    icons/108x108/hutspot.png \
    icons/128x128/hutspot.png \
    icons/172x172/hutspot.png \
    icons/256x256/hutspot.png \
    icons/hutspot-solo.svg \
    rpm/hutspot.yaml \
    rpm/hutspot.spec \
    hutspot.desktop \
    qml/hutspot.qml \
    qml/components/ArtistPicker.qml \
    qml/pages/TopStuff.qml \
    qml/pages/Devices.qml \
    qml/components/Librespot.qml \
    qml/components/Soloist.qml \
    qml/components/SoloistVolume.qml \
    qml/components/MetaInfoPanel.qml \
    qml/components/SearchResultContextMenu.qml \
    qml/components/AlbumTrackContextMenu.qml \
    qml/pages/GenreMood.qml \
    qml/pages/GenreMoodPlaylist.qml \
    qml/components/GestureArea.qml \
    qml/components/CursorHelper.qml \
    qml/pages/History.qml \
    qml/pages/Recommended.qml \
    qml/components/SearchFieldWithMenu.qml \
    qml/components/MySearchField.qml \
    qml/components/SectionDelegate.qml \
    qml/components/SortedListModel.qml \
    qml/components/QueueController.qml \
    qml/components/SpotifyController.qml \
    qml/components/PlaybackState.qml \
    qml/components/ControlPanel.qml \
    qml/components/HomeRow.qml \
    qml/components/PlayerDockPage.qml \
    qml/components/GlassyBackground.qml \
    qml/components/NetworkConnection.qml \
    qml/components/SpotifyDataCache.qml

SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172 256x256

# to disable building translations every time, comment out the
# following CONFIG line
CONFIG += sailfishapp_i18n

TRANSLATIONS += translations/hutspot.ts \
    translations/hutspot-de.ts \
    translations/hutspot-fi.ts \
    translations/hutspot-it.ts \
    translations/hutspot-sv.ts \
    translations/hutspot-zh.ts

HEADERS += \
    src/soloistaudioresource.h \
    src/soloistmaintenance.h \
    src/phonevolume.h \
    src/volumekeys.h \
    src/spotify.h \
    src/userterms.h \
    src/IconProvider.h \
    src/qdeclarativeprocess.h \
    src/qmdnsengine/bitmap_p.h \
    src/qmdnsengine/browser_p.h \
    src/qmdnsengine/cache_p.h \
    src/qmdnsengine/hostname_p.h \
    src/qmdnsengine/message_p.h \
    src/qmdnsengine/prober_p.h \
    src/qmdnsengine/provider_p.h \
    src/qmdnsengine/query_p.h \
    src/qmdnsengine/record_p.h \
    src/qmdnsengine/resolver_p.h \
    src/qmdnsengine/server_p.h \
    src/qmdnsengine/service_p.h \
    src/qmdnsengine/qmdnsengine/abstractserver.h \
    src/qmdnsengine/qmdnsengine/bitmap.h \
    src/qmdnsengine/qmdnsengine/browser.h \
    src/qmdnsengine/qmdnsengine/cache.h \
    src/qmdnsengine/qmdnsengine/dns.h \
    src/qmdnsengine/qmdnsengine/hostname.h \
    src/qmdnsengine/qmdnsengine/mdns.h \
    src/qmdnsengine/qmdnsengine/message.h \
    src/qmdnsengine/qmdnsengine/prober.h \
    src/qmdnsengine/qmdnsengine/provider.h \
    src/qmdnsengine/qmdnsengine/query.h \
    src/qmdnsengine/qmdnsengine/record.h \
    src/qmdnsengine/qmdnsengine/resolver.h \
    src/qmdnsengine/qmdnsengine/server.h \
    src/qmdnsengine/qmdnsengine/service.h \
    src/qmdnsengine/qmdnsengine_export.h \
    src/spmdns.h \
    src/connect/spconnect.h \
    src/connect/connectmdnsservice.h \
    src/systemutil.h

INCLUDEPATH += src/qmdnsengine

#QMAKE_LFLAGS += -lssl -lcrypto

PKGCONFIG += openssl libresourceqt5

CONFIG += console c++11



# Install maintenance scripts only; Spotify's binary is downloaded by the user.
soloist_tools.files = scripts/setup-soloist.sh scripts/maintain-soloist.sh
soloist_tools.path = /usr/share/$$TARGET/tools
INSTALLS += soloist_tools
DISTFILES += scripts/setup-soloist.sh scripts/maintain-soloist.sh

# Preserve the app and third-party licence texts in source distributions.
DISTFILES += LICENSE THIRD_PARTY_NOTICES.txt docs/terms.md docs/privacy.md
legal_docs.files = docs/terms.md docs/privacy.md
legal_docs.path = /usr/share/$$TARGET/legal
INSTALLS += legal_docs
