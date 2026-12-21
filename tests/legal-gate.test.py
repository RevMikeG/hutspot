"""Check that the pre-consent window cannot construct Spotify or media objects."""
from pathlib import Path

source = Path('src/hutspot.cpp').read_text()
load, main = source.split('int main(', 1)
assert 'if (!userTerms.accepted()) return;' in load
for service in ('Spotify', 'SPMDNS', 'SPConnect', 'SoloistAudioResource', 'SoloistMaintenance', 'PhoneVolume'):
    assert f'new {service}(' in load and f'new {service}(' not in main
assert main.index('if (userTerms.accepted())') < main.index('loadClient(view, userTerms)')
assert 'QTimer::singleShot(0, view' in main
assert 'qml/TermsGate.qml' in main and 'UserTerms::declined' in main
assert 'qml/hutspot.qml' in load and 'qml/hutspot.qml' not in main
for doc in ('terms.md', 'privacy.md'):
    assert f'legal/{doc}' in main
    assert Path('docs', doc).is_file()
    assert f'/usr/share/hutspot/legal/{doc}' in Path('scripts/check-release-rpm.sh').read_text()
preflight = Path('qml/TermsGate.qml').read_text()
assert 'Terms { mandatory: true }' in preflight
assert 'import "pages"' in preflight
assert not any(f'{name} {{' in preflight for name in ('Playing', 'CoverPage', 'SpotifyController', 'Soloist', 'Librespot', 'ListeningController'))
page = Path('qml/pages/Terms.qml').read_text()
assert 'userTerms.privacyText' in page and 'userTerms.termsText' in page
assert 'textFormat: Text.PlainText' in page
assert 'checked: false' in page
assert 'enabled: consent.checked && userTerms.available && !userTerms.accepted' in page
assert 'onClicked: userTerms.accept()' in page and 'onClicked: userTerms.decline()' in page
assert 'privacyOnly: true' in page
settings = Path('qml/pages/Settings.qml').read_text()
assert 'Terms.qml' in settings and 'privacyOnly: true' in settings
terms = Path('docs/terms.md').read_text()
for phrase in ('merchantability', 'non-infringement', 'third-party beneficiary', 'reverse engineer', 'derivative works', 'MIT software licence'):
    assert phrase in terms
assert "The Hutspot Solo project is responsible for its application" not in terms
assert "You are responsible for the use of your own Spotify account" in terms
assert "do not assume responsibility for how anyone uses Spotify" in terms
assert "You install and use Hutspot Solo at your own risk." in terms
assert "accept no liability for any claim, loss, damage, cost or other consequence" in terms
assert "installation, use, misuse or inability to use the application" in terms
assert "cannot lawfully be excluded or restricted" in terms
assert 'docs/terms.md docs/privacy.md' in Path('rpm/hutspot.spec').read_text()
assert 'qml/TermsGate.qml' in Path('hutspot.pro').read_text()
print('PASS: explicit consent, isolated startup, offline notice, packaged terms, user-facing access')
