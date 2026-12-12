# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Release notes into the staged feed (patcher/release/out/beta.json) before --publish.
#   python3 -I patcher/release/set-notes.py <tag> <notes.txt>
# notes.txt: one «- …» line per change (UTF-8). The body is rebuilt from scratch — header, notes, then
# the «tiktok:» / «patcher:» lines the patcher and prepare-release.sh read — so a release can never
# keep another release's notes (0.74–0.77 shipped with 0.73's: the old inline replace silently missed).
# 1.2.0: translations next to it — notes.en.txt / notes.uk.txt / notes.be.txt (same «- …» lines) — go into
# "notes_i18n"; Meow Patcher 1.2.0+ shows the changelog in its own language (Russian when there is none).
import io, json, re, sys

# Every build is staged into the beta feed first (prepare-release.sh); MEOWTOK_FEED=…/releases.json for the public one.
import os
feed_path = os.environ.get('MEOWTOK_FEED', 'patcher/release/out/beta.json')
tag, notes_file = sys.argv[1], sys.argv[2]
# Owner 2026-11-22: «в чендж логах убери вообще о фиксах багов … сделай чендж логи чистыми и красивыми».
# Bug-fix lines are dropped (and listed), every line gets a capital letter and a final full stop.
BUGFIX = re.compile(r'(исправлен|исправлено|починен|мелкие правки|стабильност|баг|больше не |теперь правда|пришли|пришлите|лог[иа]? )', re.I)

def fmt(line):
    t = line[2:].strip()
    t = t[0].upper() + t[1:]
    return '- ' + t + ('' if re.search(r'[.!?…]$', t) else '.')

def tidy(lines, name):
    out, dropped = [], []
    for l in lines:
        if not l.startswith('- '):
            sys.exit('%s: every line must start with "- "' % name)
        t = l[2:].strip()
        if BUGFIX.search(t):
            dropped.append(l)
            continue
        out.append(fmt(l))
    return out, dropped

raw = [l.rstrip() for l in io.open(notes_file, encoding='utf-8') if l.strip()]
notes, dropped = tidy(raw, notes_file)
for l in dropped:
    print('dropped (bug fix / logs): ' + l)
if not notes:
    sys.exit('notes: nothing left after dropping bug-fix lines — write what is new')
feed = json.load(io.open(feed_path, encoding='utf-8'))
rel = next((r for r in feed if r['tag_name'] == tag), None)
if rel is None:
    sys.exit('no release %s in the feed' % tag)
body = rel.get('body') or ''
meta = [l for l in body.split('\n') if re.match(r'^(tiktok|patcher|sha256 )', l)]
if len([l for l in meta if not l.startswith('sha256 ')]) < 2:
    sys.exit('unexpected body of %s: %r' % (tag, body[:120]))
rel['body'] = '\n'.join(notes) + '\n\n' + '\n'.join(meta)
# The patcher IPA is rebuilt on every stage: older entries point at the same file name — same digest.
cur = next((a for a in feed[0]['assets'] if a['name'].startswith('MeowPatcher')), None)
aligned = 0
for r in feed[1:]:
    for a in r['assets']:
        if cur and a['name'] == cur['name'] and a['digest'] != cur['digest']:
            a['digest'], a['size'] = cur['digest'], cur['size']
            aligned += 1
# Owner 2026-11-22: «чендж логи переводи всегда на все языки патчера» — every line needs en/uk/be. A translation comes
# from notes.<lang>.txt (line by line, same order as notes.txt) or, without that file, from the translation memory
# notes-i18n.json; new lines given in the files are added to the memory. Missing → no release.
HERE = os.path.dirname(os.path.abspath(__file__))
MEM_PATH = os.path.join(HERE, 'notes-i18n.json')
mem = json.load(io.open(MEM_PATH, encoding='utf-8')) if os.path.exists(MEM_PATH) else {}
stem = notes_file[:-4] if notes_file.endswith('.txt') else notes_file
LANGS = ('en', 'uk', 'be')
for lang in LANGS:
    f = '%s.%s.txt' % (stem, lang)
    if not os.path.exists(f):
        continue
    lines = [l.rstrip() for l in io.open(f, encoding='utf-8') if l.strip()]
    if len(lines) != len(raw) or not all(x.startswith('- ') for x in lines):
        sys.exit('%s: must have the same %d «- …» lines as %s' % (f, len(raw), notes_file))
    for r, t in zip(raw, lines):
        if r in dropped:
            continue
        mem.setdefault(fmt(r), {})[lang] = fmt(t)
lost = [(l, x) for l in notes for x in LANGS if not mem.get(l, {}).get(x)]
if lost:
    for l, x in lost:
        print('NO %s TRANSLATION: %s' % (x, l))
    sys.exit('translations missing: add notes.en.txt / notes.uk.txt / notes.be.txt next to %s' % notes_file)
i18n = {x: '\n'.join(mem[l][x] for l in notes) for x in LANGS}
rel['notes_i18n'] = i18n
json.dump(dict(sorted(mem.items())), io.open(MEM_PATH, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
json.dump(feed, io.open(feed_path, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print('%s: %d note lines, translations: %s; patcher digest aligned in %d older entries'
      % (tag, len(notes), ', '.join(sorted(i18n)) or 'none', aligned))
