# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Owner 2026-11-22: «чендж логи переводи всегда на все языки патчера, и показывается именно твой язык всегда».
# Fills "notes_i18n" {en, uk, be} of every release in a feed from the translation memory notes-i18n.json
# ({"<ru line>": {"en": …, "uk": …, "be": …}}), line by line, so a changelog composed or edited in the patcher's
# «В открытый патчер» is translated too. A line missing from the memory is listed and the run fails (exit 1):
# add it to notes-i18n.json and run again — no release goes out half-translated.
#   python3 -I patcher/release/apply-i18n.py <feed.json> [<feed.json> …]          # write
#   python3 -I patcher/release/apply-i18n.py --check <feed.json> …                 # only report
import io, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
LANGS = ("en", "uk", "be")
MACHINE = re.compile(r'^`?(sha256 |patcher:|tiktok:)', re.I)


def memory():
    return json.load(io.open(os.path.join(HERE, "notes-i18n.json"), encoding="utf-8"))


def lines_of(body):
    return [l.strip() for l in (body or "").split("\n") if l.strip() and not MACHINE.match(l.strip())]


def main(args):
    check = args[:1] == ["--check"]
    feeds = args[1:] if check else args
    mem, missing, changed = memory(), [], 0
    for path in feeds:
        feed = json.load(io.open(path, encoding="utf-8"))
        for r in feed:
            ru = lines_of(r.get("body"))
            if not ru:
                if r.pop("notes_i18n", None) is not None: changed += 1
                continue
            lost = [l for l in ru if l not in mem or any(not mem[l].get(x) for x in LANGS)]
            if lost:
                missing += [(path, r["tag_name"], l) for l in lost]
                continue
            i18n = {x: "\n".join(mem[l][x] for l in ru) for x in LANGS}
            if r.get("notes_i18n") != i18n:
                r["notes_i18n"] = i18n
                changed += 1
        if not check:
            json.dump(feed, io.open(path, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    for path, tag, l in missing:
        print("NO TRANSLATION %s %s: %s" % (os.path.basename(path), tag, l))
    print("%s: %d release(s) %s, %d line(s) without translation"
          % ("check" if check else "write", changed, "would change" if check else "updated", len(missing)))
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
