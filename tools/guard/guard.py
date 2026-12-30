#!/usr/bin/env python3
"""Blocks commits and pushes that contain keys, personal data files or a personal identity.

It reports the file, line and rule of each finding, and never the matching text.

Modes
  pre-commit          scan staged files and the commit identity
  commit-msg FILE     scan a commit message
  pre-push            scan the full history of every branch being pushed
  history [REV ...]   scan the full history of REV (default: HEAD)

Exact values are read from the variables in KEY_VARS when they are set. When a key
is held outside the session, its value is unknown here and the shape rules apply.
"""
import base64
import binascii
import os
import re
import subprocess
import sys
import urllib.parse

KEY_VARS = ("STEP_API_KEY", "MISTRAL_API_KEY")
WINDOW = 12
NOREPLY = b"@users.noreply.github.com"

SHAPES = [
    ("private key block", rb"-----BEGIN [A-Z ]*PRIVATE KEY"),
    ("service key prefix", rb"\b(?:sk|pk|rk)[-_][A-Za-z0-9_-]{20,}"),
    ("GitHub token", rb"\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})"),
    ("cloud access key", rb"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b|\bAIza[A-Za-z0-9_-]{30,}"),
    ("chat or model hub token", rb"\bxox[abprs]-[A-Za-z0-9-]{10,}|\bhf_[A-Za-z0-9]{20,}"),
    ("signed web token", rb"\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{5,}"),
    ("bearer credential", rb"(?i)\bbearer\s+[A-Za-z0-9._-]{20,}"),
    ("key assignment", rb"(?i)(?:api[_-]?key|secret|passw(?:or)?d|(?:auth|access)[_-]?token)"
                       rb"[\"']?\s*[:=]\s*[\"']?[A-Za-z0-9_./+-]{16,}"),
]
SHAPES = [(name, re.compile(rx)) for name, rx in SHAPES]
LONG_RUN = re.compile(rb"[A-Za-z0-9]{28,}")
PIECE = re.compile(rb"[A-Z]?[a-z]+|[A-Z]+|[0-9]+")

BLOCKED_FILES = re.compile(
    r"(?i)(^|/)\.env($|\.)|\.(vcf|vcard|abbu|csv|tsv|xlsx?|sqlite3?|db|store|store-wal|store-shm"
    r"|sqlite-wal|sqlite-shm|p12|pfx|cer|pem|key|keychain|mobileprovision|zip|dmg|pkg|xcresult)$")


def git(*args, data=None):
    return subprocess.run(("git",) + args, input=data, stdout=subprocess.PIPE, check=True).stdout


def exact_needles():
    """Every form in which a known key could be recognised, by variable name."""
    needles = []
    for var in KEY_VARS:
        value = os.environ.get(var, "").strip().encode()
        if not value or value == b"proxy-injected":
            continue
        if len(value) < WINDOW:
            sys.exit(f"guard: {var} is set but too short to check. Blocking to be safe.")
        parts = {value[i:i + WINDOW] for i in range(len(value) - WINDOW + 1)}
        parts |= {value[::-1], binascii.hexlify(value), binascii.hexlify(value).upper(),
                  value.decode().encode("utf-16-le"), urllib.parse.quote(value).encode()}
        for pad in range(3):
            encoded = base64.b64encode(b"\0" * pad + value)
            parts.add(encoded[4:-4])
            parts.add(encoded[4:-4].replace(b"+", b"-").replace(b"/", b"_"))
        needles.append((var, re.compile(b"|".join(re.escape(p) for p in sorted(parts, key=len)))))
    return needles


def private_words():
    """Personal words to keep out of the repo, listed in a file that lives outside it."""
    path = subprocess.run(("git", "config", "cram.privateWords"),
                          stdout=subprocess.PIPE).stdout.decode().strip()
    if not path:
        return []
    with open(path, "rb") as f:
        words = [w.strip() for w in f if w.strip()]
    return [re.compile(rb"(?i)" + re.escape(w)) for w in words]


def looks_random(run):
    """Random strings break into far shorter pieces than names such as followUpDateFormatter do."""
    if not re.search(rb"[a-z]", run) or not re.search(rb"[A-Z]", run):
        return False
    pieces = PIECE.findall(run)
    rate, numbers = len(pieces) / len(run), sum(p.isdigit() for p in pieces)
    return rate >= 0.40 or (numbers >= 1 and rate >= 0.32) or (numbers >= 2 and rate >= 0.24)


class Scanner:
    def __init__(self):
        self.exact = exact_needles()
        self.words = private_words()
        self.findings = []

    def add(self, where, rule, data=None, at=0):
        line = f", line {data.count(10, 0, at) + 1}" if data is not None else ""
        item = f"{where}{line}: {rule}"
        if item not in self.findings:
            self.findings.append(item)

    def content(self, where, data):
        joined = re.sub(rb"[\s\"'+\\]", b"", data)
        for var, rx in self.exact:
            m = rx.search(data)
            if m:
                self.add(where, f"contains the value of {var}", data, m.start())
            elif rx.search(joined):
                self.add(where, f"contains the value of {var}, split into pieces")
        for rx in self.words:
            for m in rx.finditer(data):
                self.add(where, "contains a private word", data, m.start())
        for name, rx in SHAPES:
            for m in rx.finditer(data):
                self.add(where, f"looks like a key ({name})", data, m.start())
        if b"\0" not in data[:8000]:
            for m in LONG_RUN.finditer(data):
                if looks_random(m.group()):
                    self.add(where, "looks like a key (long random string)", data, m.start())

    def path(self, where, path):
        if BLOCKED_FILES.search(path):
            self.add(where, "this kind of file must not be in the repo")
        self.content(f"{where} (file name)", path.encode())

    def identity(self, where, ident):
        email = ident[ident.rfind(b"<") + 1:ident.rfind(b">")]
        if not email.endswith(NOREPLY):
            self.add(where, "commit email is not a GitHub no-reply address")
        self.content(where, ident)

    def staged(self):
        for kind in ("GIT_AUTHOR_IDENT", "GIT_COMMITTER_IDENT"):
            self.identity(kind, git("var", kind).strip())
        names = git("diff", "--cached", "--name-only", "--no-renames", "--diff-filter=ACMT", "-z")
        for raw in names.split(b"\0"):
            if raw:
                path = raw.decode("utf-8", "surrogateescape")
                self.path(path, path)
                entry = git("ls-files", "-s", "--", path).split()
                if entry and entry[0] != b"160000":
                    self.content(path, git("cat-file", "blob", entry[1].decode()))

    def history(self, revs):
        """All commits, messages, identities, file names and file versions reachable from revs."""
        listing = git("rev-list", "--objects", *revs).splitlines()
        paths = dict(line.partition(b" ")[::2] for line in listing)
        ids = b"\n".join(paths) + b"\n"
        out, pos, commits = git("cat-file", "--batch", data=ids), 0, 0
        while pos < len(out):
            end = out.index(b"\n", pos)
            oid, kind, size = out[pos:end].split()
            data = out[end + 1:end + 1 + int(size)]
            pos = end + 2 + int(size)
            short = oid[:9].decode()
            if kind == b"commit":
                commits += 1
                head, _, message = data.partition(b"\n\n")
                for field in re.findall(rb"^(?:author|committer) (.*)$", head, re.M):
                    self.identity(f"commit {short}", field)
                self.content(f"commit {short} message", message)
            elif kind == b"tag":
                self.content(f"tag {short}", data)
            elif kind == b"blob":
                path = paths[oid].decode("utf-8", "surrogateescape")
                self.content(f"{path} (version {short})", data)
        for rev in git("rev-list", *revs).decode().split():
            tree = git("ls-tree", "-r", "-z", "--name-only", rev)
            for raw in tree.split(b"\0"):
                if raw and raw not in self.seen_paths:
                    self.seen_paths.add(raw)
                    path = raw.decode("utf-8", "surrogateescape")
                    self.path(path, path)
        return commits

    seen_paths = set()


def main(argv):
    mode, rest = (argv[1] if len(argv) > 1 else ""), argv[2:]
    scan, scope = Scanner(), ""
    if mode == "pre-commit":
        scan.staged()
        scope = "staged files"
    elif mode == "commit-msg":
        with open(rest[0], "rb") as f:
            text = re.sub(rb"(?m)^#.*\n?", b"", f.read())
        scan.content("commit message", text)
        scope = "commit message"
    elif mode == "pre-push":
        if os.environ.get("CRAM_LEAD") != "1":
            sys.exit("guard: BLOCKED. Only the lead session may push.")
        refs = [line.split() for line in sys.stdin.read().splitlines()]
        shas = sorted({r[1] for r in refs if len(r) == 4 and set(r[1]) != {"0"}})
        for ref in refs:
            scan.content("branch name", " ".join(ref[::2]).encode())
        scope = f"{scan.history(shas) if shas else 0} commits, full history"
    elif mode == "history":
        scope = f"{scan.history(rest or ['HEAD'])} commits, full history"
    else:
        sys.exit(__doc__)
    known = {var for var, _ in scan.exact}
    note = ", ".join(f"{v}: {'exact value + shape' if v in known else 'shape only'}" for v in KEY_VARS)
    if scan.findings:
        print(f"guard: BLOCKED ({scope}). Matching text is not shown.", file=sys.stderr)
        for item in scan.findings[:40]:
            print(f"  - {item}", file=sys.stderr)
        return 1
    print(f"guard: clean ({scope}; {note})", file=sys.stderr)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except (subprocess.CalledProcessError, OSError, ValueError) as error:
        sys.exit(f"guard: BLOCKED, the check could not finish ({type(error).__name__}).")
