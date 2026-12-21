"""Release package, user documentation and launcher consistency."""
from pathlib import Path
import re
import struct
import xml.etree.ElementTree as ET

spec = Path("rpm/hutspot.spec").read_text()
yaml = Path("rpm/hutspot.yaml").read_text()
def fields(text, key):
    return re.findall(r"^" + re.escape(key) + r":\s*(.+)$", text, re.M)
for key in ("Name", "Summary", "Version", "Release", "Group", "URL", "License"):
    assert len(fields(yaml, key)) == 1, f"Duplicate/missing YAML {key}"
    assert fields(yaml,key) == fields(spec,key), f"RPM metadata mismatch: {key}"
assert fields(spec,"Name") == ["hutspot"]
version = fields(spec,"Version")[0] + "-" + fields(spec,"Release")[0]
assert "Hutspot Solo " + version in Path("qml/pages/About.qml").read_text()
for dep in ("curl","amber-qml-plugin-mpris","libatomic"):
    assert f"Requires:   {dep}" in spec
    assert f"- {dep}" in yaml
assert "install -m 644 LICENSE THIRD_PARTY_NOTICES.txt %{buildroot}%{_datadir}/%{name}/licenses/" in spec
assert "\n%{_bindir}/%{name}\n" in spec
assert "install -m 755 scripts/maintain-soloist.sh scripts/setup-soloist.sh" in spec
notices = Path("THIRD_PARTY_NOTICES.txt").read_text()
for name in ("Nathan Osman", "Andre Somers", "Akos Polster", "José Manuel Pérez", "kimmoli", "Creative Commons"):
    assert name in notices
assert "Traceback" not in notices
project = Path("hutspot.pro").read_text()
assert "src/o2/" not in project
assert "rpm/hutspot.changes.in" not in project
assert "for size in 86 108 128 172 256; do" in spec
for n in (86,108,128,172,256):
    assert f"icons/{n}x{n}/hutspot.png" in project
assert not Path("qml/components/WebAuth.qml").exists()
assert not Path("qml/components/DevicePixelRatioHack.js").exists()
# All launcher exports must be RGBA and share a valid source artboard matching
# the supplied 86px Sailfish silhouette and original application ID.
svg = ET.parse("icons/hutspot-solo.svg").getroot()
assert svg.attrib["viewBox"] == "0 0 86 86"
assert "M84.277,0.3H43" in Path("icons/hutspot-solo.svg").read_text()
for n in (86,108,128,172,256):
    data = Path(f"icons/{n}x{n}/hutspot.png").read_bytes()
    assert data.startswith(b"\x89PNG\r\n\x1a\n")
    assert struct.unpack(">IIBB",data[16:26]) == (n,n,8,6)
# User-facing docs should avoid personal authorship/testing attributions,
# private information, and obsolete installation labels.
docs = [Path("README.md"),Path("CHANGELOG.md"),*Path("docs").glob("*.md")]
assert Path("docs/privacy.md") in docs
for doc in docs:
    content = doc.read_text()
    assert not re.search(r"\b(?:chatgpt|rev[m]ikeg|mike green|ai-generated|written by|device[- ]tested by)\b",content,re.I), doc
    for target in re.findall(r"\]\(([^)]+)\)", content):
        if target.startswith(("http:", "https:", "#")):
            continue
        path = target.split("#",1)[0]
        if path:
            assert (doc.parent / path).exists(), f"{doc} has broken local link: {path}"
assert version in Path("docs/installation.md").read_text()
for path in Path("translations").glob("*.ts"):
    ts = ET.parse(path).getroot()
    assert any(e.text == "Disconnect Spotify account" for e in ts.iter("source")), path
    assert any(e.text == "Privacy information" for e in ts.iter("source")), path
print("PASS: matching RPM metadata, licence notices, exact launcher outline and export sizes, user documentation links and refreshed catalogues")
