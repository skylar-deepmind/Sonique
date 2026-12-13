"""Reject private metadata and common local-only artifacts before publication."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys


def git(*args):
    return subprocess.check_output(["git", *args])


PRIVATE_FILE = re.compile(
    rb"(?:^|/)(?:\.env(?!\.example$)(?:\..*)?|\.netrc|(?:secrets|captures|diagnostics|"
    rb"xcuserdata|\.build|[^/]*\.(?:app|xcarchive|xcresult))/.*|[^/]*\.(?:p8|p12|pfx|pem|key|"
    rb"cer|mobileprovision|provisionprofile|pcap\w*|pklg|btsnoop|snoop|log|ips|crash|bin|"
    rb"trace|ipa|local\.xcconfig|private\.xcconfig))$", re.I
)
PRIVATE_TEXT = re.compile(
    rb"(?:[\w.+-]+@(?!users\.noreply\.github\.com\b)[a-z0-9.-]+\.[a-z]{2,}\b"
    rb"|/(?:Users|home)/[^/\s]+/|(?<![0-9a-f])(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}(?![0-9a-f])"
    rb"|\bDEVELOPMENT_TEAM\s*[:=]\s*[\"']?[A-Z0-9]{10}\b)", re.I
)


def inspect(data, location):
    if PRIVATE_TEXT.search(data):
        raise SystemExit(f"Private contact, path or identifier in {location}. Inspect locally.")


def check(tip):
    sha = git("rev-parse", "--verify", "--end-of-options", tip + "^{object}").strip().decode()
    seen = set()
    while git("cat-file", "-t", sha).strip() == b"tag":
        tag = git("cat-file", "tag", sha)
        inspect(tag, "tag metadata")
        sha = tag.splitlines()[0].split()[1].decode()
    if git("cat-file", "-t", sha).strip() != b"commit":
        raise SystemExit("Expected a commit or a tag pointing to a commit.")
    for rev in git("rev-list", sha).decode().splitlines():
        inspect(git("cat-file", "commit", rev), rev[:10])
        for entry in git("ls-tree", "-rz", rev).split(b"\0"):
            if not entry:
                continue
            meta, path = entry.split(b"\t", 1)
            _, kind, oid = meta.split()
            inspect(path, rev[:10])
            if PRIVATE_FILE.search(path):
                raise SystemExit(f"Local-only file in {rev[:10]}. Inspect paths locally.")
            if kind == b"blob" and oid not in seen:
                inspect(git("cat-file", "blob", oid.decode()), rev[:10])
                seen.add(oid)

    local = Path(os.fsdecode(git("rev-parse", "--git-path", "tools/gitleaks").strip()))
    scanner = local if local.is_file() else shutil.which("gitleaks")
    if not scanner:
        raise SystemExit("Install Gitleaks 8 before publishing.")
    subprocess.run([scanner, "git", "--redact", "--no-banner", "--log-opts=" + sha, "."],
                   check=True)


if __name__ == "__main__":
    check(sys.argv[1] if len(sys.argv) > 1 else "HEAD")
