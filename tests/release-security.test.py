"""Basic credential and receiver-artifact check of the tracked source tree.

Not a substitute for secret scanning or a review of commit history. Prints only
file names and rule labels so a failed check cannot leak the matched value.
"""
import re
import subprocess
from pathlib import Path

tracked = subprocess.check_output(["git", "ls-files", "-z"]).decode().split("\0")
paths = [Path(name) for name in tracked if name and Path(name).is_file()]
forbidden_names = re.compile(r"^(?:\.env(?:\..+)?|credentials\.json|soloist\.env|soloist(?:\.exe|\.previous)?|soloist_release_.*\.(?:zip|tar\.gz))$", re.I)
forbidden_exts = {".pem", ".key", ".p12", ".pfx", ".rpm"}
patterns = {
    "private key": re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH |DSA |ENCRYPTED )?PRIVATE KEY-----"),
    "GitHub access token": re.compile(r"\b(?:gh[pousr]_[a-zA-Z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})\b"),
    "AWS access key": re.compile(r"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b"),
    "literal Spotify credential": re.compile(r"(?:client[_-]?secret|refresh[_-]?token|access[_-]?token|soloist_api_key)\s*[:=]\s*['\"][A-Za-z0-9._~+/=-]{24,}['\"]", re.I),
}
issues=[]
spotify_source = Path("src/spotify.cpp").read_text(encoding="utf-8")
if re.search(r"[\"'][0-9a-fA-F]{32}[\"']", spotify_source):
    issues.append(("src/spotify.cpp", "literal Spotify client ID"))
for path in paths:
    if (forbidden_names.fullmatch(path.name) and path.name != ".env.example") or path.suffix.lower() in forbidden_exts:
        issues.append((str(path),"private or generated artifact"))
    if path.stat().st_size > 2_000_000 or path.suffix.lower() in {".png", ".jpg", ".webp", ".gif", ".zip"}:
        continue
    try: content=path.read_text(encoding="utf-8")
    except UnicodeError: continue
    for label, pattern in patterns.items():
        if pattern.search(content): issues.append((str(path),label))
assert not issues, "Potential credential/artifact (values withheld): " + repr(issues)
print(f"PASS: credential/artifact patterns checked across {len(paths)} tracked files")
