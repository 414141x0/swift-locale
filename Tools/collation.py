"""Makes the tables of the collation from the files of Unicode's CLDR.

    python3 Tools/collation.py <folder of CLDR's common> <UnicodeData.txt> <output.swift>

Every weight of the root order becomes a rank, with room in between. Rules of languages are carried out here, by putting new places into an
ordered list, so that a program only has to look weights up.
"""
import bisect, collections, glob, os, re, sys, unicodedata
import xml.etree.ElementTree as ET
from pack import Pack

common, ucd, target = sys.argv[1:4]

# ---- characters
CCC, DEC, UPPER = {}, {}, set()
for l in open(ucd):
    f = l.split(';'); c = int(f[0], 16)
    if f[3] != '0': CCC[c] = int(f[3])
    if f[5] and f[5][0] != '<': DEC[c] = [int(x, 16) for x in f[5].split()]
    if f[2] == 'Lu': UPPER.add(c)
HANS = [int(l.split(';')[0], 16) for l in open(ucd) if '<CJK Ideograph' in l and int(l.split(';')[0], 16) >= 0x20000]
def full(c):
    if 0xAC00 <= c < 0xD7A4:
        i = c - 0xAC00; t = i % 28
        return [0x1100 + i // 588, 0x1161 + i % 588 // 28] + ([0x11A7 + t] if t else [])
    return [y for x in DEC[c] for y in full(x)] if c in DEC else [c]
def nfd(s):
    o = [y for c in s for y in full(ord(c))]
    i = 0
    while i < len(o):
        if CCC.get(o[i]):
            j = i
            while j < len(o) and CCC.get(o[j]): j += 1
            o[i:j] = sorted(o[i:j], key=lambda c: CCC[c]); i = j
        i += 1
    return ''.join(map(chr, o))

# ---- the root order
root = {}
for l in open(common + '/uca/allkeys_CLDR.txt'):
    m = re.match(r'([0-9A-F ]+?)\s*; ((?:\[[^\]]+\])+)', l)
    if m: root[''.join(chr(int(c, 16)) for c in m[1].split())] = [tuple(int(x, 16) for x in c) for c in re.findall(r'\[[.*](\w+)\.(\w+)\.(\w+)\]', m[2])]

# Groups that can change places, each from the first character that belongs to it.
groups, weights = [], []
for l in open(common + '/uca/FractionalUCA.txt'):
    m = re.match(r'FDD1 [0-9A-F]+;\s*\[(\w\w(?: \w\w)*).*# (.+?) first primary', l)
    if m: groups.append((m[2], m[1])); continue
    m = re.match(r'[0-9A-F]+;\s*\[(\w\w(?: \w\w)*), [^\]]*\][^[]*\[(\w+)\.', l)
    if m: weights.append((m[1], int(m[2], 16)))
weights.sort()
codes = dict(SPACE='zspc', PUNCTUATION='zpun', SYMBOL='zsym', CURRENCY='zcur', DIGIT='zdig', LATIN='Latn', GREEK='Grek', CYRILLIC='Cyrl', GEORGIAN='Geor', ARMENIAN='Armn', HEBREW='Hebr', ARABIC='Arab', SYRIAC='Syrc', THAANA='Thaa', NKO='Nkoo', ETHIOPIC='Ethi', DEVANAGARI='Deva', BENGALI='Beng', GURMUKHI='Guru', GUJARATI='Gujr', ORIYA='Orya', TAMIL='Taml', TELUGU='Telu', KANNADA='Knda', MALAYALAM='Mlym', SINHALA='Sinh', THAI='Thai', LAO='Laoo', TIBETAN='Tibt', MYANMAR='Mymr', KHMER='Khmr', MONGOLIAN='Mong', CHEROKEE='Cher', HANGUL='Hang', HIRAGANA='Kana', BOPOMOFO='Bopo', ADLAM='Adlm')
known = {'latn': 'Latn'}
prims = sorted({c[0] for v in root.values() for c in v if c[0]} - {p for p in range(0xFB00, 0x10000)})
uca_first = {}
for name, at in groups:
    i = bisect.bisect(weights, (at, 0xFFFF))
    if i == len(weights): continue
    uca_first.setdefault(weights[i][1], (codes.get(name.upper().replace('_', ''), None), name))
# Han characters have weights made of two parts. They, and what comes after, aren't in the table.
ranks, leads, lead, order, single = {}, [], 2, [], {}
rank = 32
free = set()
latin = {root[c][0][0]: c for c in 'abcdefghijklmnopqrstuvwxyz0123456789'}
latin[root[' '][0][0]] = ' '
def align():
    global rank
    while rank % 32: rank += 1
count = 0
for p in prims:
    if p in uca_first and uca_first[p][0] or not order:
        align(); lead += 1; g = (uca_first.get(p) or ('',))[0]
        if order and order[-1][0] == g: order[-1][2] = lead
        else: order.append([g, lead, lead])
        # A place in front of all of a group, so that what a language puts before its first letter still belongs to it.
        ranks[p - 0.5] = rank; leads.append((rank, lead)); free.add(rank + 1); rank += 2
    if p in latin:
        # What is used most gets a byte of its own, and what is between it and the next one another.
        lead += 1; single[rank] = lead; lead += 1; order[-1][2] = lead
    ranks[p] = rank
    leads.append((rank, lead)); rank += 1
    # The rules for Burmese put hundreds of syllables behind one vowel.
    if order[-1][0] == 'Mymr': free.add(rank); rank += 1
assert rank < 32768, rank
align()
prims = sorted(ranks)
print('ranks', rank, 'leads', lead, order)
OLD = lead + 1      # Tangut and other scripts of its kind
HAN = OLD + 1      # tailored orders of Han characters: two bytes of place
CORE = HAN + 2      # Han characters of the first plane, then those of A, then of the planes 2 and 3
OPEN = CORE + 4     # what has no weight: three bytes
LAST = OPEN + 1
order.append(['Hani', HAN, OPEN - 1])
secs = sorted({c[1] for v in root.values() for c in v if c[1]})
SEC = {s: 800 + i * 200 if i else 200 for i, s in enumerate(secs)}
assert secs[0] == 0x20
UP = {8, 9, 10, 11, 12, 14, 0x11, 0x12, 0x1D}
def tert(t): return t << 9 | (1 if t in UP else 0)

# A weight of the root is (uca primary, secondary, tertiary). One of a language has places in lists instead.
def is_han(p): return 0xFB40 <= p < 0xFBC0

class Row:
    "Places of one kind in order. Those of the root stay where they are."
    def __init__(self, fixed): self.items = list(fixed)
    def after(self, x, new):
        self.items.insert(self.items.index(x) + 1, new)
    def before(self, x, new): self.items.insert(self.items.index(x), new)

class Language:
    def __init__(self):
        self.map, self.options, self.sup = {}, {}, set()
        self.prim, self.sec, self.ter = {}, {}, {}     # base → list of new ones after it
        self.n = 0
        self.table = root
        self.han = []; self.han_at = {}
        self.korean = {}
        self.longest = 3
    # -- looking up
    def ces(self, s, override=None):
        s = nfd(s); out = []; i = 0; chars = list(s)
        while i < len(chars):
            best = None
            for l in range(min(self.longest, len(chars) - i), 0, -1):
                k = ''.join(chars[i:i + l])
                if k in self.map or k in root and not (l > 1 and k[0] in self.sup): best = l; break
            if not best:
                c = ord(chars[i]); out += self.implicit(c); i += 1; continue
            k = ''.join(chars[i:i + best]); j = i + best; last = 0
            # Marks that go together with it though others are between them.
            while j < len(chars) and CCC.get(ord(chars[j])):
                cc = CCC[ord(chars[j])]
                if cc > last and (k + chars[j] in self.map or k + chars[j] in root and k[0] not in self.sup): k += chars.pop(j); continue
                last = cc; j += 1
            out += self.map[k] if k in self.map else [c for c in root[k]]
            i += best
        return out
    def implicit(self, c):
        if unicodedata.category(chr(c)) == 'Cn' and not 0x20000 <= c < 0x34000 and not 0x4E00 <= c < 0xA000 and not 0x3400 <= c < 0x4DC0: return [(('open', c), 0x20, 2)]
        han = 0x4E00 <= c < 0xA000 or 0x3400 <= c < 0x4DC0 or 0x20000 <= c < 0x34000 or 0xFA0E <= c < 0xFA2A
        return [(('han' if han else 'open', c), 0x20, 2)]
    # -- rows of places
    def row(self, kind, key):
        d = getattr(self, kind)
        if key not in d:
            if kind == 'prim': d[key] = Row([key])
            elif kind == 'sec': d[key] = Row(secs if key == 0 else [0x20])
            else: d[key] = Row(sorted({c[2] for v in root.values() for c in v if c[2] and (key[0], key[1]) == c[:2]} | {2}) if isinstance(key[0], int) and isinstance(key[1], int) else [2])
        return d[key]
    def base(self, p): return self.home[p] if isinstance(p, str) else p
    home = None
    def new(self, kind, key, at, is_before):
        self.n += 1; name = '%s%d' % (kind[0], self.n)
        r = self.row(kind, key)
        (r.before if is_before else r.after)(at, name)
        return name
    def place(self, reset, strength, before):
        "The weights right after those of the reset."
        ce = list(reset)
        while ce:
            p, s, t = ce[-1]
            if (1 if p else 2 if s else 3 if t else 4) <= strength: break
            ce.pop()
        if not ce: ce = [(0, 0, 0)]
        p, s, t = ce[-1]
        if strength == 1:
            if p == 'han!' or isinstance(p, tuple) and p[0] == 'last':
                name = ('tail', len(self.han)); self.han.append(None); q = name
            else:
                b = self.home.get(p, p)
                if before:
                    if p == b and isinstance(p, int):
                        i = prims.index(p); b = prims[i - 1]; r = self.row('prim', b); q = self.new('prim', b, r.items[-1], False)
                    else: q = self.new('prim', b, p, True)
                else: q = self.new('prim', b, p, False)
                self.home[q] = b
            ce[-1] = (q, 0x20, 2)
        elif strength == 2: ce[-1] = (p, self.new('sec', p, s or 0x20, before), 2)
        elif strength == 3: ce[-1] = (p, s, self.new('ter', (p, s), t or 2, before))
        return ce
    def follow(self, last, strength):
        # Han characters in one long row, one after the other.
        p = last[-1][0]
        if strength == 1 and isinstance(p, tuple) and p[0] == 'tail':
            self.han.append(None); return last[:-1] + [(('tail', len(self.han) - 1), 0x20, 2)]
        return self.place(last, strength, False)

def files(name): return common + '/collation/' + name + '.xml'
def read(name, kind):
    "The rules of a language, for one use."
    f = name.replace('-', '_')
    if f == 'und': f = 'root'
    if not os.path.exists(files(f)): return None
    found = [c for c in ET.parse(files(f)).getroot().iter('collation') if c.get('type') == kind]
    short = [c for c in found if c.get('alt') == 'short'] or [c for c in found if c.get('alt') is None]
    return short[0].findtext('cr') if short else None

def tokens(s):
    "Characters with whether they are quoted."
    i = 0
    while i < len(s):
        c = s[i]
        if c == '#':
            while i < len(s) and s[i] != '\n': i += 1
            continue
        if c == "'":
            if s[i + 1:i + 2] == "'": yield "'", True; i += 2; continue
            i += 1
            while s[i] != "'":
                if s[i:i + 2] == '\\u': yield chr(int(s[i + 2:i + 6], 16)), True; i += 6
                else: yield s[i], True; i += 1
            i += 1; continue
        if c == '\\':
            if s[i + 1] == 'u': yield chr(int(s[i + 2:i + 6], 16)), True; i += 6
            elif s[i + 1] == 'U': yield chr(int(s[i + 2:i + 10], 16)), True; i += 10
            else: yield s[i + 1], True; i += 2
            continue
        yield ' ' if c in '\u200e\u200f\u2028\u2029\x85' else c, False; i += 1

SPECIAL = {'last regular': lambda: [(('last',), 0x20, 2)], 'first regular': lambda: root['`'][:1], 'last primary ignorable': lambda: [(0, secs[-1], 2)],
           'last tertiary ignorable': lambda: [(0, 0, 0)], 'first primary ignorable': lambda: [(0, 0x21, 2)], 'last variable': lambda: [(max(p for p in prims if p < root['`'][0][0]), 0x20, 2)],
           'first secondary ignorable': lambda: [(0, 0, 0)], 'first tertiary ignorable': lambda: [(0, 0, 0)], 'last secondary ignorable': lambda: [(0, 0, 0)], 'first variable': lambda: root['\t'][:1]}

def compile_(L, text, depth=0):
    ts = list(tokens(text)); i = 0
    last = None; state = None; reset = None
    def skip():
        nonlocal i
        while i < len(ts) and not ts[i][1] and ts[i][0].isspace(): i += 1
    def word():
        nonlocal i
        skip(); s = ''
        while i < len(ts) and (ts[i][1] or not ts[i][0] in '&<=|/[' and not ts[i][0].isspace()): s += ts[i][0]; i += 1
        return s
    def bracket():
        nonlocal i
        d = 0; s = ''
        while True:
            c, q = ts[i]; i += 1
            if not q and c == '[': d += 1
            if not q and c == ']':
                d -= 1
                if d == 0: return s[1:].strip()
            s += c
    while True:
        skip()
        if i >= len(ts): break
        c, q = ts[i]
        if q: raise Exception('rule? ' + c)
        if c == '[':
            b = bracket()
            if b.startswith('import '):
                m = re.match(r'import ([\w-]+?)(?:-u-co-([\w-]+))?$', b); name, kind = m[1], {None: 'standard', 'phonebk': 'phonebook', 'trad': 'traditional'}.get(m[2], m[2])
                t = read(name, kind)
                if t is None: raise Exception('import ' + b)
                compile_(L, t, depth + 1)
            elif b.startswith('suppressContractions'):
                L.sup |= set(expand(re.sub(r'^\S+ \[|\]$', '', b)))
            else:
                k, _, v = b.partition(' '); L.options[k] = v
            continue
        if c == '&':
            i += 1; skip(); before = 0
            last = None
            while i < len(ts) and ts[i] == ('[', False):
                b = bracket()
                if b.startswith('before'): before = int(b[-1])
                else: last = SPECIAL[b]()
                skip()
            reset = None
            if last is None: reset = word(); last = L.ces(reset)
            state = before
            continue
        if c in '<=':
            n = 0
            while i < len(ts) and ts[i] == ('<', False): n += 1; i += 1
            if n == 0: i += 1; n = 5
            star = i < len(ts) and ts[i] == ('*', False)
            if star: i += 1
            if star:
                skip(); s = []
                while i < len(ts) and (ts[i][1] or not ts[i][0] in '&<=[#'):
                    ch, q = ts[i]; i += 1
                    if not q and ch.isspace(): continue
                    if not q and ch == '-' and s:
                        while ts[i][0].isspace(): i += 1
                        s += [chr(x) for x in range(ord(s[-1]) + 1, ord(ts[i][0]) + 1)]; i += 1; continue
                    s.append(ch)
                items = [(x, '', '') for x in s]
            else:
                x, pre, ext = word(), '', ''; skip()
                if i < len(ts) and ts[i] == ('|', False): i += 1; pre, x = x, word(); skip()
                if i < len(ts) and ts[i] == ('/', False): i += 1; ext = word()
                items = [(x, pre, ext)]
            for x, pre, ext in items:
                if n <= 3: last = L.place(last, n, True) if state else L.follow(last, n)
                state = 0
                if n == 2 and reset and 0xAC00 <= ord(reset[0]) < 0xD7A4 and len(reset) == 1 and 0x3400 <= ord(x[0]) and len(x) == 1:
                    L.korean.setdefault(ord(reset), (reset, []))[1].append(x)
                key = nfd(pre + x); v = (L.ces(pre) if pre else []) + list(last) + (L.ces(ext) if ext else [])
                L.map[key] = v; L.longest = max(L.longest, len(key))
            continue
        raise Exception('rule? %r at %d of %r' % (c, i, ''.join(x[0] for x in ts[max(0, i - 30):i + 10])))

def expand(s):
    out = []; q = [x for x in tokens(s)]
    i = 0
    while i < len(q):
        c, e = q[i]
        if c.isspace() and not e: i += 1; continue
        if c == '-' and not e and out: out += [chr(x) for x in range(ord(out[-1]) + 1, ord(q[i + 1][0]) + 1)]; i += 2; continue
        out.append(c); i += 1
    return out

# ---- units of 21 bits
#   rank << 5 | tertiary                      a character with a primary weight of the root
#   1 << 20 | kind << 18 | payload            0: a mark, 1: several (offset), 2: one that others can join (offset), 3: a character by its number (in the next unit)
pool, offsets = [], {}
def simple(c):
    p, s, t = c
    if p == 0: return 1 if t == 0 else 1 << 20 | secs.index(s) << 5 | t if s else None
    assert s == 0x20, c
    return ranks[p] << 5 | t
def units(ces, own):
    out = []; i = 0
    while i < len(ces):
        c = ces[i]
        if isinstance(c[0], int) and is_han(c[0]) and all(isinstance(x, int) for x in c):
            q = ces[i + 1][0]; out += [1 << 20 | 3 << 18, (c[0] & 0x3F) << 15 | q & 0x7FFF, c[2]]; i += 2; continue
        if isinstance(c[0], int) and c[0] >= 0xFB00: out += [1 << 20 | 3 << 18, 0x1FFF00 | c[0] & 0xFF, 2]; i += 1; continue
        if isinstance(c[0], tuple) and c[0][0] in ('han', 'open') and isinstance(c[1], int) and isinstance(c[2], int): out += [1 << 20 | 3 << 18, c[0][1], c[2]]; i += 1; continue
        if own is not None and not all(isinstance(x, int) for x in c): out += own(c); i += 1; continue
        out.append(simple(c)); i += 1
    return out
def put(pool, offsets, seq):
    k = tuple(seq)
    if k not in offsets: offsets[k] = len(pool); pool.extend(k)
    return offsets[k]
def value(ces, pool, offsets, own=None, always=False):
    u = units(ces, own)
    if not u: u = [1]
    if len(u) == 1 and not (own is not None and u[0] >> 18 == 7): return u[0]
    return 1 << 20 | 1 << 18 | put(pool, offsets, [len(u)] + u)
def node(tree, pool, offsets, own=None):
    "tree: (weights or None, {next character: tree})"
    v = value(tree[0], pool, offsets, own) if tree[0] is not None else 0
    if not tree[1]: return v
    kids = [x for c in sorted(tree[1]) for x in (ord(c), node(tree[1][c], pool, offsets, own))]
    return 1 << 20 | 2 << 18 | put(pool, offsets, [v, len(kids) // 2] + kids)
def forest(keys, look):
    trees = {}
    for k in sorted(keys, key=len):
        if len(k) == 1: trees[k] = (look(k), {}); continue
        t = trees.setdefault(k[0], (look(k[0]), {}))
        for c in k[1:-1]: t = t[1].setdefault(c, (None, {}))
        old = t[1].get(k[-1]); t[1][k[-1]] = (look(k), old[1] if old else {})
    return trees

R = Language(); R.home = {}
single_keys = {k: v for k, v in root.items()}
flat = {}
for k, t in forest([k for k in root], lambda k: root.get(k) or R.implicit(ord(k))).items(): flat[ord(k)] = node(t, pool, offsets)
for c in DEC:
    # What is made of parts mustn't look like a letter that stands for itself: marks behind it can go between the parts.
    if 1 < flat.get(c, 0) < 1 << 20 and len(full(c)) > 1: flat[c] = 1 << 20 | 1 << 18 | put(pool, offsets, [1, flat[c]])
print('root', len(flat), 'pool', len(pool))

data = Pack()
# Blocks of 64, or only a first weight where one follows the other.
index, blocks, seen = [], [], {}
for b in range(0, 0x30000 >> 6):
    v = [flat.get(b << 6 | i, 0) for i in range(64)]
    if v[0] and v[0] < 1 << 20 and all(v[i] == v[0] + (i << 5) for i in range(64)): index += [1, v[0]]; continue
    k = tuple(v)
    if not any(k): index += [2, 0]; continue
    if k not in seen: seen[k] = len(blocks) // 64; blocks += v
    index += [0, seen[k]]
assert all(v == 1 for c, v in flat.items() if c >= 0x30000), [hex(c) for c in flat if c >= 0x30000][:9]
print('ignored', hex(min(c for c in flat if c >= 0x30000)), hex(max(flat)))
print('blocks', len(blocks) // 64, 'linear', index[::2].count(1))
data.units('blocks', index); data.units('weights', blocks); data.units('several', pool)
lt = [0] * (32768 >> 5)
for r, l in leads: lt[r >> 5] = l if lt[r >> 5] == 0 else lt[r >> 5]
# From the first digit to the last letter of Latin the first byte changes with every other rank.
lo = min(single); fine = {r: l for r, l in leads}
dig = [r for r in single]; a, z = ranks[root['0'][0][0]], max(r for r, l in leads if l <= max(single.values()) + 1)
data.units('leads', lt)
data.units('narrow', [a, z] + [single[r] << 1 | 1 if r in single else fine.get(r, 0) << 1 for r in range(a, z + 1)])
data.units('space', [ranks[root[' '][0][0]], single[ranks[root[' '][0][0]]]])
marks = sorted(list(CCC.items()) + [(c, CCC[full(c)[0]]) for c in DEC if c not in CCC and full(c)[0] in CCC]); data.units('chinese', HANS)
data.units('marks', [x for c, k in marks for x in (c, k)])
dec = sorted(c for c in DEC); data.units('parts', [x for c in dec for x in (lambda f: (c, put_dec(f)))(full(c))] if False else [])
pd, po = [], {}
rows = []
for c in dec:
    f = full(c); rows += [c, put(pd, po, [len(f)] + f)]
data.units('composed', rows); data.units('letters', pd)
data.text('groups', ' '.join('%s:%d-%d' % (g, a, b) for g, a, b in order if g))
data.constants(old=OLD, han=HAN, core=CORE, open=OPEN, last=LAST, regular=[o for o in order if o[0] == 'zsym'][0][1], digits=single[ranks[root['0'][0][0]]])

# ---- languages
def tailor(name, kind):
    t = read(name, kind)
    if t is None: return None
    L = Language(); L.home = {}
    compile_(L, t)
    # Letters with marks can come as one character too.
    names = dict(L.map)
    if L.map or L.sup:
        for c in DEC:
            s = nfd(chr(c))
            if s in names: L.map[chr(c)] = names[s]; continue
            if not any(x in names or x in L.sup for x in s) and not any(k[0] in s for k in names if len(k) > 1): continue
            v = L.ces(s)
            if v != root.get(chr(c)): L.map[chr(c)] = v
        for x in L.sup:
            if x not in L.map and x in root: L.map.setdefault(x, root[x])
            for c in DEC:
                if nfd(chr(c))[0] == x and chr(c) not in L.map: L.map[chr(c)] = L.ces(chr(c))
    return L

def encode(L):
    # Weights
    n1 = {}
    for b, r in L.prim.items():
        at = r.items.index(b)
        assert at == 0 and len(r.items) < (510 if ranks[b] + 1 in free else 256), (b, len(r.items))
        for i, x in enumerate(r.items[1:]): n1[x] = (ranks[b] + i // 255, i % 255 + 1)
    def spread(r, weight):
        out = {}; items = r.items
        fixed = [i for i, x in enumerate(items) if isinstance(x, int)]
        for i, x in enumerate(items):
            if isinstance(x, int): out[x] = weight(x); continue
            below = [j for j in fixed if j < i]
            if below: out[x] = weight(items[below[-1]]) + (i - below[-1]) * 2
            else: out[x] = weight(items[fixed[0]]) - (fixed[0] - i) * 2
        v = list(out.values()); assert v == sorted(set(v)), (items, v)
        return out
    S = {k: spread(r, lambda s: SEC[s]) for k, r in L.sec.items()}
    T = {k: spread(r, tert) for k, r in L.ter.items()}
    ces, at = [], {}
    def own(c):
        p, s, t, up = c
        if isinstance(p, tuple): w = [('tail', p[1]) if p[0] == 'tail' else p][0]; pw = (1, w[1]) if w[0] == 'tail' else (2, w[1])
        elif isinstance(p, str): pw = (0, n1[p][0] << 1 | 1, n1[p][1])
        elif p == 0: pw = (0, 0, 0)
        elif is_han(p): raise Exception('han %r' % (c,))
        else: pw = (0, ranks[p] << 1, 0)
        sw = S[p][s] if isinstance(s, str) else SEC[s] if s else 0
        tw = T[(p, s)][t] if isinstance(t, str) else tert(t)
        if t: tw = tw & ~1 | up
        rec = (pw[0], pw[1], pw[2] if len(pw) > 2 else 0, sw, tw)
        if rec not in at: at[rec] = len(ces) // 5; ces.extend(rec)
        return [1 << 20 | 3 << 18 | 1, at[rec]]
    look = lambda k: rest[k] if k in rest else (root[k] if k in root else L.implicit(ord(k)))
    han = [None] * len(L.han); rest = {}; hanja = {c for y, cs in L.korean.values() for c in cs}
    for k, v in L.map.items():
        if k not in hanja and len(k) == 1 and len(v) == 1 and isinstance(v[0][0], tuple) and v[0][0][0] == 'tail' and v[0][1:] == (0x20, 2) and han[v[0][0][1]] is None: han[v[0][0][1]] = ord(k)
        else: rest[k] = v
    # Chinese characters of Korean stand behind the syllable that they are read as, one after the other.
    if L.korean:
        for q, (syllable, chars) in L.korean.items():
            for c in chars: del rest[c]
        han = [x for q, (y, cs) in sorted(L.korean.items()) for x in [ord(y)] + [ord(c) for c in cs]]
    def cased(k, c):
        plain = isinstance(c[1], int) and isinstance(c[2], int) and (isinstance(c[0], (int, float)) or c[0][0] in ('han', 'open'))
        return c if plain else c + (1 if any(ord(x) in UPPER for x in nfd(k)[:1]) else 0,)
    rest = {k: [cased(k, c) for c in v] for k, v in rest.items()}
    keys = set(rest)
    for k in list(keys):
        if len(k) > 1:
            keys |= {q for q in root if len(q) > 1 and q[0] == k[0] and q[0] not in L.sup}
    for q in root:
        # A single character changed, and the root knows longer texts that begin with it.
        if len(q) > 1 and q[0] in keys and q[0] not in L.sup: keys.add(q)
    pool, off = [], {}
    over = [(ord(k), node(t, pool, off, own)) for k, t in sorted(forest(keys, look).items())]
    opts = 0
    if L.options.get('caseFirst') == 'upper': opts |= 1
    if L.options.get('backwards') == '2': opts |= 2
    if L.options.get('alternate') == 'shifted': opts |= 4
    if L.korean: opts |= 8
    r = L.options.get('reorder', '').split()
    alias = {'space': 'zspc', 'punct': 'zpun', 'symbol': 'zsym', 'currency': 'zcur', 'digit': 'zdig', 'Hira': 'Kana', 'others': 'Zzzz'}
    r = [alias.get(x, x) for x in r]
    # What isn't in the order of the root keeps its number. A gap in the row of Han characters means that something else is there.
    return [opts, len(over), len(pool), len(ces) // 5, len(han)] + [x for o in over for x in o] + pool + ces + [h or 0 for h in han], r

made = {}
KINDS = {'standard': '', 'phonebook': 'phonebook', 'traditional': 'traditional', 'search': 'search', 'stroke': 'stroke', 'zhuyin': 'zhuyin', 'pinyin': '', 'compat': 'compat', 'dictionary': 'dictionary', 'phonetic': 'phonetic', 'digits-after': 'digits-after', 'eor': 'eor'}
if __name__ == '__main__':
    total = 0
    for f in sorted(glob.glob(common + '/collation/*.xml')):
        name = os.path.basename(f)[:-4]
        kinds = sorted({c.get('type') for c in ET.parse(f).getroot().iter('collation')})
        for k in kinds:
            if k not in KINDS or name == 'root' and k == 'standard': continue
            L = tailor('und' if name == 'root' else name, k)
            if L is None: print('no rules', name, k); continue
            u, r = encode(L)
            label = ('und' if name == 'root' else name.replace('_', '-')) + ('/' + KINDS[k] if KINDS[k] else '')
            made[label] = (u, r, L); total += len(u)
            data.language(label, u, r)
            if len(u) > 2500: print(label, len(u), 'units, han', u[4])
    print('search', sum(len(m[0]) for k, m in made.items() if 'search' in k) * 3 // 1024); print(len(made), 'orders', total * 3 // 1024, 'KB')
    data.write(target, 'CollationData', "Weights of characters, from Unicode's CLDR 49 and Unicode 18.")
