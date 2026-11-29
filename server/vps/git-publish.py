#!/usr/bin/env python3
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#
# 2.1.12 (owner: «сделай, что если я бету в открытый выкладываю, то она выкладывается и на гит»).
# Runs on the server (skytok-gitpublish.path: whenever the public feed changes; skytok-gitpublish.timer: every 15 min
# as a fallback). For every release in the public feed whose sources were put here at beta time
# (/var/lib/skytok/git-pending/<mod version>.tar.gz, by tools/git-sync.sh --stash) and that is not on the git yet,
# the export is committed to the server's own Forgejo (skytok/SkyTok) under the public release's tag and pushed.
# Only what is public goes out: a beta stays a file in a root-only folder until the owner promotes it.
import fcntl, json, os, shutil, subprocess, sys, tarfile, tempfile, time

FEED = "/var/lib/skytok/releases/releases.json"
# 2.1.19 (owner: «сделай, что даже если из патчера бету я выкладываю, то и на гите она появляется»): betas go out too.
BETA_FEED = "/var/lib/skytok/releases/beta/releases.json"
PENDING = "/var/lib/skytok/git-pending"
DONE = os.path.join(PENDING, "done")
WORK = "/var/lib/skytok/git-work"
ENVF = "/etc/skytok/forgejo-admin.env"
REPO = "127.0.0.1:3000/skytok/SkyTok.git"
KEEP = {".git", "PRIVACY.md", ".gitignore"}
AUTHOR = ["-c", "user.name=nebeesny (небесный)", "-c", "user.email=noreply@skytok.site"]


def log(msg):
    print(time.strftime("%Y-%m-%d %H:%M:%S"), msg, flush=True)


# The work tree belongs to the service user while this runs as root: without safe.directory git refused every run
# («detected dubious ownership»), so nothing reached git.skytok.site after 2.0.
SAFE = ["-c", f"safe.directory={WORK}"]


def git(*args, cwd=None, check=True):
    r = subprocess.run(["git", *SAFE, *args], cwd=cwd or WORK, capture_output=True, text=True)
    if check and r.returncode != 0:
        raise RuntimeError(f"git {' '.join(a if 'skytok:' not in a else '<url>' for a in args)}: {r.stderr.strip()[:300]}")
    return r.stdout.strip()


def token():
    for line in open(ENVF, encoding="utf-8"):
        if line.startswith("FORGEJO_TOKEN="):
            return line.split("=", 1)[1].strip()
    raise RuntimeError("no FORGEJO_TOKEN")


def ensure_work(url):
    if not os.path.isdir(os.path.join(WORK, ".git")):
        shutil.rmtree(WORK, ignore_errors=True)
        subprocess.run(["git", *SAFE, "clone", "-q", url, WORK], check=True, capture_output=True)
        git("remote", "set-url", "origin", f"http://{REPO}")   # the token is never stored in the clone
    git("fetch", "-q", url, "main")
    git("reset", "-q", "--hard", "FETCH_HEAD")
    git("clean", "-qfdx")


def scrub(root):
    """2.1.19 (owner: «в гите поменяй @nebeesny на @nebeesny»): exports stashed before that rule still carry the old
    nickname in a few places; nothing with it is committed."""
    import re
    cp = os.path.join(root, "COPYRIGHT")
    if os.path.exists(cp):
        s = open(cp, encoding="utf-8").read()
        s = re.sub(r"Авторство и доп\. условия: ранее проект вёлся под юзернеймом @nebeesny;.*?переданы @nebeesny\.",
                   "Автор и владелец проекта: @nebeesny («небесный»).", s, flags=re.S)
        open(cp, "w", encoding="utf-8").write(s)
    # Compiled Python caches carry the builder's home path: never in the git.
    for d, ds, fs in os.walk(root):
        if os.sep + ".git" in d:
            continue
        for x in [x for x in ds if x == "__pycache__"]:
            shutil.rmtree(os.path.join(d, x), ignore_errors=True)
        for f in fs:
            if f.endswith(".pyc"):
                os.remove(os.path.join(d, f))
    old = os.path.join(root, "patcher", "release", "setup-repos.sh")
    if os.path.exists(old):
        os.remove(old)
    for d, _, fs in os.walk(root):
        if os.sep + ".git" in d:
            continue
        for f in fs:
            p = os.path.join(d, f)
            try:
                s = open(p, encoding="utf-8").read()
            except (UnicodeDecodeError, OSError):
                continue
            if "nebeesny" not in s:
                continue
            s = re.sub(r";?\s*", "", s)
            for a, b in (("@nebeesny", "@nebeesny"), ("@nebeesny", "@nebeesny"), ("nebeesny", "nebeesny"), ("nebeesny", "nebeesny")):
                s = s.replace(a, b)
            open(p, "w", encoding="utf-8").write(s)


def publish(rel, pack, url):
    tag = rel["tag_name"]
    name = rel.get("name") or f"SkyTok {tag.lstrip('v')}"
    if rel.get("prerelease"):
        name += " (бета)"
    ensure_work(url)
    for entry in os.listdir(WORK):
        if entry in KEEP:
            continue
        p = os.path.join(WORK, entry)
        shutil.rmtree(p) if os.path.isdir(p) and not os.path.islink(p) else os.remove(p)
    with tarfile.open(pack) as t:
        for m in t.getmembers():   # nothing outside the work tree, no links out of it
            if m.name.startswith("/") or ".." in m.name.split("/") or m.issym() or m.islnk():
                raise RuntimeError(f"unsafe entry in {pack}: {m.name}")
        t.extractall(WORK)
    scrub(WORK)
    git("add", "-A")
    if git("status", "--porcelain"):
        git(*AUTHOR, "commit", "-q", "-m", f"{name}\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>")
    git("tag", "-f", tag)
    git("push", "-q", url, "HEAD:main")
    git("push", "-q", "-f", url, tag)
    log(f"published {tag} ({name}) to git.skytok.site")


def alias(tag, built_as, url):
    ensure_work(url)
    git("fetch", "-q", url, f"refs/tags/{built_as}:refs/tags/{built_as}")
    git("tag", "-f", tag, f"{built_as}^{{commit}}")
    git("push", "-q", "-f", url, tag)
    log(f"tagged {tag} on {built_as} (public release of that build)")


def main():
    os.makedirs(DONE, exist_ok=True)
    lock = open(os.path.join(PENDING, ".lock"), "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return 0   # another run is at it
    try:
        feed = json.load(open(FEED, encoding="utf-8"))
    except Exception as e:
        log(f"cannot read the public feed: {e}")
        return 1
    try:
        beta = json.load(open(BETA_FEED, encoding="utf-8"))
    except Exception:
        beta = []
    # Oldest first across both feeds, one entry per tag; a beta promoted under another number gets a second tag.
    for rel in feed:   # a public entry is public, whatever flag it was copied with
        rel["prerelease"] = False
    beta_dates = {r.get("tag_name"): r.get("published_at") or "" for r in beta}

    def pack_version(rel):
        return str(rel.get("mod_version") or (rel.get("tag_name") or "").lstrip("v").split("-")[0])

    # One entry per tag, the public one winning. Ordered by when the SOURCES were built (a public release made from
    # beta 3.4 sorts where 3.4 was built, not when it was promoted), so the history follows the code.
    by_tag = {}
    for rel in beta + feed:
        if rel.get("tag_name"):
            by_tag[rel["tag_name"]] = rel
    merged = sorted(by_tag.values(),
                    key=lambda r: (beta_dates.get("v" + pack_version(r)) or r.get("published_at") or "",
                                   r.get("tag_name") != "v" + pack_version(r)),   # the beta before its public alias
                    reverse=True)
    feed = merged
    url = f"http://skytok:{token()}@{REPO}"
    rc = 0
    for rel in reversed(feed):   # oldest first, so the git history follows the releases
        tag = rel.get("tag_name") or ""
        ver = str(rel.get("mod_version") or tag.lstrip("v").split("-")[0])
        pack = os.path.join(PENDING, f"{ver}.tar.gz")
        if not tag or os.path.exists(os.path.join(DONE, tag)):
            continue
        built_as = f"v{ver}"
        if tag != built_as and os.path.exists(os.path.join(DONE, built_as)):
            # A public release renumbered from a beta that is already on the git: its tag goes on that commit.
            try:
                alias(tag, built_as, url)
                open(os.path.join(DONE, tag), "w").write(time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()) + "\n")
            except Exception as e:
                log(f"{tag}: not tagged: {e}")
                rc = 1
            continue
        if not os.path.exists(pack):
            continue
        try:
            publish(rel, pack, url)
            open(os.path.join(DONE, tag), "w").write(time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()) + "\n")
        except Exception as e:
            log(f"{tag}: not published: {e}")
            rc = 1
    return rc


if __name__ == "__main__":
    sys.exit(main())
