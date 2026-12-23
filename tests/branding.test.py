"""Branding and in-place upgrade compatibility checks, without a device."""
from pathlib import Path
import re
import struct

def read(path):
    return Path(path).read_text()

desktop = read('hutspot.desktop')
assert re.search(r'^Name=Hutspot Solo$', desktop, re.M)
assert re.search(r'^Name\[de\]=Hutspot Solo$', desktop, re.M)
assert re.search(r'^Exec=hutspot$', desktop, re.M)
assert re.search(r'^Icon=hutspot$', desktop, re.M)
spec = read('rpm/hutspot.spec')
assert re.search(r'^Name:\s*hutspot$', spec, re.M)
version = re.search(r'^Version:\s*([0-9.]+)$', spec, re.M)
release = re.search(r'^Release:\s*([0-9]+)$', spec, re.M)
assert version and release
assert f'Hutspot Solo {version.group(1)}-{release.group(1)}' in read('qml/pages/About.qml')
assert 'rgrnetalk\nMike Green' in read('qml/pages/About.qml')
assert 'qsTr("Hutspot Solo")' in read('qml/cover/CoverPage.qml')
assert 'TARGET = hutspot' in read('hutspot.pro')
assert 'setOrganizationName("wdehoog")' in read('src/hutspot.cpp')
assert 'setApplicationName("hutspot")' in read('src/hutspot.cpp')
assert '"/hutspot/listening-progress-v1"' in read('qml/components/ListeningController.qml')
assert '"/hutspot/playback_backend"' in read('qml/hutspot.qml')
assert 'defaultValue: "Hutspot Queue"' in read('qml/hutspot.qml')
assert 'spotify-pkce/refreshToken' in read('src/spotify.cpp')
assert 'hutspot-soloist.service' in read('qml/components/Soloist.qml')
assert '.local/share/hutspot-soloist' in read('qml/components/Soloist.qml')
assert '.config/hutspot-soloist/soloist.env' in read('scripts/maintain-soloist.sh')
assert Path('icons/hutspot-solo.svg').is_file()
for n in (86,108,128,172,256):
    png = Path(f'icons/{n}x{n}/hutspot.png').read_bytes()
    assert png[:8] == b'\x89PNG\r\n\x1a\n'
    assert png[12:16] == b'IHDR'
    w,h,depth,colour = struct.unpack('>IIBB', png[16:26])
    assert (w,h) == (n,n)
    assert colour == 6, 'RGBA launcher icon required'
print('PASS: Hutspot Solo identity, all five launcher sizes, original app and service namespaces retained')

for file in ('qml/pages/NavigationMenu.qml','qml/components/NavigationMenuDialog.qml','qml/components/NavigationPanel.qml'):
    assert 'ShowHelp' not in read(file), file
    assert 'About' in read(file), file
assert 'About Hutspot Solo' in read('qml/pages/Settings.qml')
assert 'qsTr("Spotify Soloist")' in read('qml/pages/Settings.qml')
assert 'Spotify Soloist (experimental)' not in read('qml/pages/Settings.qml')
for file in Path('translations').glob('*.ts'):
    assert '<source>Spotify Soloist</source>' in file.read_text(), file
    assert 'Spotify Soloist (experimental)' not in file.read_text(), file
print('PASS: Help removed from every navigation style and About reachable from Settings')
