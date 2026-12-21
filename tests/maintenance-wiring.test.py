"""Static checks for the RPM wiring and direct playlist navigation."""
from pathlib import Path
import re

def source(name):
    return Path(name).read_text()

spec = source("rpm/hutspot.spec")
version = re.search(r"^Version:\s*(\S+)", spec, re.M).group(1)
release = re.search(r"^Release:\s*(\S+)", spec, re.M).group(1)
assert f'Hutspot Solo {version}-{release}' in source("qml/pages/About.qml")
assert f"Release: {release}" in source("rpm/hutspot.yaml")
assert "scripts/maintain-soloist.sh scripts/setup-soloist.sh" in spec
for file in ["src/soloistmaintenance.cpp", "src/soloistmaintenance.h", "qml/pages/Playlists.qml"]:
    assert file in source("hutspot.pro"), file
for file in ["qml/pages/NavigationMenu.qml", "qml/components/NavigationMenuDialog.qml"]:
    assert "ShowPlaylistsPage" in source(file), file
app = source("qml/hutspot.qml")
assert "case Util.HutspotMenuItem.ShowPlaylistsPage:" in app
assert "pages/Playlists.qml" in app
assert 'setContextProperty("soloistMaintenance", &soloistMaintenance)' in source("src/hutspot.cpp")
assert "soloistMaintenance.check()" in source("qml/components/Soloist.qml")
assert "m_process.start(program, args)" in source("src/soloistmaintenance.cpp")
assert "m_timeout.start" in source("src/soloistmaintenance.cpp")
engine = source("qml/components/Soloist.qml")
page = source("qml/pages/SoloistMaintenance.qml")
assert "binaryPresent: soloistMaintenance.binaryPresent" in engine
assert "installationComplete: unitConfigured && binaryPresent" in engine
assert 'engine.runMaintenance("key", secret.text.trim(), false)' in page
assert 'engine.installationComplete ? "update" : "install"' in page
assert 'engine.installationComplete ? qsTr("Download and update") : qsTr("Download and install")' in page
assert "app.soloist.installationComplete" in source("qml/pages/GuidedSetup.qml")
assert 'engine.unitConfigured || engine.serviceAvailable' not in page
print("Maintenance and playlist navigation wiring checks passed")
