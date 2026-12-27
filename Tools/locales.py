"""Makes the texts of languages from the files of Unicode's CLDR.

    python3 Tools/locales.py <folder with the JSON packages of CLDR> <output.swift>

Every text has a number. A language says only what its parent says differently, one text after the other.
"""
import json, os, re, sys
from pack import Pack, escape

base, target = sys.argv[1:3]
def load(package, *path):
    p = os.path.join(base, package, *path)
    return json.load(open(p)) if os.path.exists(p) else None
def main(package, l, name):
    d = load(package, 'main', l, name + '.json')
    return d['main'][l] if d else {}
sup = lambda n: load('core', 'supplemental', n + '.json')['supplemental']

levels = load('core', 'coverageLevels.json')['effectiveCoverageLevels']
have = set(os.listdir(os.path.join(base, 'dates-full', 'main')))
names = sorted(l for l in have if levels.get(l) in ('modern', 'moderate') or l == 'und')
explicit = sup('parentLocales')['parentLocales']['parentLocale']
def parent(l):
    if l == 'und': return None
    p = explicit.get(l) or (l.rsplit('-', 1)[0] if '-' in l else 'und')
    return p if p in have else parent(p)
for l in list(names):
    while l != 'und':
        l = parent(l)
        if l not in names: names.append(l)
names.sort()
def depth(l): return 0 if l == 'und' else 1 + depth(parent(l))

PLURAL = ['zero', 'one', 'two', 'few', 'many', 'other']
PERIODS = ['am', 'pm', 'noon', 'midnight', 'morning1', 'morning2', 'afternoon1', 'afternoon2', 'evening1', 'evening2', 'night1', 'night2']
DAYS = ['sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat']
SIZES = ['wide', 'abbreviated', 'narrow']
FIELDS = ['year', 'quarter', 'month', 'week', 'day', 'hour', 'minute', 'second']
LISTS = ['standard', 'standard-short', 'standard-narrow', 'or', 'or-short', 'or-narrow', 'unit', 'unit-short', 'unit-narrow']
OTHER = {'buddhist': 0, 'japanese': 0, 'roc': 0, 'persian': 12, 'islamic': 12, 'hebrew': 13, 'indian': 12, 'coptic': 13, 'ethiopic': 13, 'chinese': 12, 'dangi': 12}
UNITS = ['duration-year', 'duration-month', 'duration-week', 'duration-day', 'duration-hour', 'duration-minute', 'duration-second', 'duration-millisecond',
         'digital-byte', 'digital-kilobyte', 'digital-megabyte', 'digital-gigabyte', 'digital-terabyte',
         'length-kilometer', 'length-meter', 'length-centimeter', 'length-millimeter', 'length-mile', 'length-yard', 'length-foot', 'length-inch',
         'mass-kilogram', 'mass-gram', 'mass-pound', 'mass-ounce', 'temperature-celsius', 'temperature-fahrenheit', 'temperature-generic',
         'speed-kilometer-per-hour', 'speed-mile-per-hour', 'speed-meter-per-second', 'volume-liter', 'volume-milliliter', 'volume-gallon', 'energy-kilocalorie', 'concentr-percent']
SYMBOLS = ['decimal', 'group', 'minusSign', 'plusSign', 'percentSign', 'infinity', 'nan', 'exponential']
CURRENCIES = sorted(c for c, v in main('numbers-full', 'en', 'currencies')['numbers']['currencies'].items() if any('_from' in x[c] and '_to' not in x[c] and x[c].get('_tender') != 'false' for r in sup('currencyData')['currencyData']['region'].values() for x in r if c in x))
LANGUAGES = sorted({l for l in names if '-' not in l and l != 'und'} | {'zh-Hans', 'zh-Hant', 'sr-Latn', 'sr-Cyrl', 'en-US', 'en-GB', 'es-419', 'pt-BR', 'pt-PT', 'fr-CA', 'ku', 'la', 'eo', 'sa', 'bo', 'tl', 'mi', 'haw', 'lb', 'mt', 'yi'} - {'tl'})

skeletons, intervals = set(), set()
def gregorian(l): return main('dates-full', l, 'ca-gregorian')['dates']['calendars']['gregorian']
def other(l, c):
    d = main('cal-%s-full' % c if c != 'generic' else 'dates-full', l, 'ca-' + c)
    return d['dates']['calendars'][c] if d else {}
for l in names:
    for c in [gregorian(l)] + [other(l, x) for x in ['generic'] + list(OTHER)]:
        f = c.get('dateTimeFormats', {})
        skeletons |= {k for k in f.get('availableFormats', {}) if '-' not in k}
    for k, v in gregorian(l)['dateTimeFormats']['intervalFormats'].items():
        if isinstance(v, dict): intervals |= {k + ':' + x for x in v if '-' not in x}
skeletons = sorted(skeletons); intervals = sorted(intervals)

def plain(x): return x.get('_value') if isinstance(x, dict) and '_value' in x else x if isinstance(x, str) else None
def system(n, name, s): return n.get('%s-numberSystem-%s' % (name, s), {})
layout, ORDER = {}, []
def texts(l):
    "All texts of a language in their order, None where there is none."
    out = []
    def add(name, values):
        values = list(values)
        if l == 'und': layout[name] = (len(out), len(values)); ORDER.append(name)
        else: assert layout[name] == (len(out), len(values)), (l, name)
        out.extend(values)
    g = gregorian(l)
    for form in ['format', 'stand-alone']:
        add('months' + ('Alone' if form != 'format' else ''), [g['months'][form][s].get(str(m)) for s in SIZES for m in range(1, 13)])
    for form in ['format', 'stand-alone']:
        add('days' + ('Alone' if form != 'format' else ''), [g['days'][form][s].get(d) for s in SIZES + ['short'] for d in DAYS])
    for form in ['format', 'stand-alone']:
        add('quarters' + ('Alone' if form != 'format' else ''), [g['quarters'][form][s].get(str(d)) for s in SIZES for d in range(1, 5)])
    add('periods', [g['dayPeriods']['format'][s].get(p) for s in SIZES for p in PERIODS])
    add('eras', [g['eras'][k].get(e) for k in ['eraNames', 'eraAbbr', 'eraNarrow'] for e in '01'])
    L = ['full', 'long', 'medium', 'short']
    add('dates', [plain(g['dateFormats'][k]) for k in L])
    add('times', [plain(g['timeFormats'][k]) for k in L])
    f = g['dateTimeFormats']; at = g.get('dateTimeFormats-atTime', {}).get('standard', {})
    add('joined', [plain(f[k]) for k in L] + [plain(at.get(k)) if at.get(k) else None for k in L])
    add('skeletons', [f['availableFormats'].get(k) for k in skeletons])
    add('append', [f['appendItems'].get(k) for k in ['Era', 'Year', 'Quarter', 'Month', 'Week', 'Day', 'Day-Of-Week', 'Hour', 'Minute', 'Second', 'Timezone', 'Date-Timezone', 'Time-Day-Of-Week']])
    add('intervals', [f['intervalFormats']['intervalFormatFallback']] + [f['intervalFormats'].get(k.split(':')[0], {}).get(k.split(':')[1]) for k in intervals])
    # The other calendars. What the usual ones say already isn't said again.
    q = other(l, 'generic'); qf = q.get('dateTimeFormats', {}).get('availableFormats', {})
    def joins(o):
        x = o.get('dateTimeFormats', {}); y = o.get('dateTimeFormats-atTime', {}).get('standard', {})
        return [plain(x.get(k)) for k in L] + [plain(y.get(k)) for k in L]
    generic = [plain(q['dateFormats'][k]) for k in L] + [qf.get(k) for k in skeletons] + joins(q)
    add('generic', generic)
    for c, n in OTHER.items():
        o = other(l, c)
        a = o.get('dateTimeFormats', {}).get('availableFormats', {})
        own = [plain(o.get('dateFormats', {}).get(k)) for k in L] + [a.get(k) for k in skeletons] + joins(o)
        add(c, own if c in ('chinese', 'dangi') else [None if x == y else x for x, y in zip(own, generic)])
        m = o.get('months', {}).get('format', {})
        if n: add(c + 'Months', [m.get(s, {}).get(str(i)) for s in SIZES[:2] for i in range(1, n + 1)] + ([m.get(s, {}).get('7-yeartype-leap') for s in SIZES[:2]] if c == 'hebrew' else []))
        e = o.get('eras', {}); ks = sorted((int(k) for k in e.get('eraAbbr', {}) if k.isdigit()))
        ks = ks[-5:] if c == 'japanese' else [0, 1] if c in ('roc', 'ethiopic', 'islamic') else [1] if c == 'coptic' and 1 in ks else [0]
        add(c + 'Eras', [e.get(k, {}).get(str(i)) for k in ['eraNames', 'eraAbbr', 'eraNarrow'] for i in ks])
    cy = other(l, 'chinese')
    add('cycles', [cy.get('cyclicNameSets', {}).get('years', {}).get('format', {}).get('abbreviated', {}).get(str(i)) for i in range(1, 61)])
    lp = cy.get('monthPatterns', {}).get('format', {})
    add('leapMonths', [lp.get(s, {}).get('leap') for s in SIZES])
    # Near things, lists
    d = main('dates-full', l, 'dateFields')['dates']['fields']
    r = []
    for u in FIELDS:
        for s in ['', '-short', '-narrow']:
            x = d.get(u + s, {})
            r += [x.get('relative-type-%d' % i) for i in range(-2, 3)] + [x.get('relativeTime-type-' + w, {}).get('relativeTimePattern-count-' + p) for w in ['past', 'future'] for p in PLURAL]
    add('near', r)
    add('partNames', [d.get(k, {}).get('displayName') for k in ['era', 'year', 'quarter', 'month', 'week', 'day', 'weekday', 'hour', 'minute', 'second', 'zone']])
    p = main('misc-full', l, 'listPatterns')['listPatterns']
    add('lists', [p.get('listPattern-type-' + t, {}).get(k) for t in LISTS for k in ['2', 'start', 'middle', 'end']])
    # Numbers
    n = main('numbers-full', l, 'numbers')['numbers']; s = n['defaultNumberingSystem']
    add('digits', [s, n.get('minimumGroupingDigits')])
    for name, z in [('symbols', s), ('latinSymbols', 'latn')]:
        y = system(n, 'symbols', z); c = system(n, 'currencyFormats', z)
        add(name, [y.get(k) for k in SYMBOLS])
        add(name.replace('ymbols', 'tyles').replace('sty', 'numberSty') if name == 'symbols' else 'latinStyles',
            [system(n, 'decimalFormats', z).get('standard'), system(n, 'percentFormats', z).get('standard'), c.get('standard'), c.get('accounting'), c.get('standard-alphaNextToNumber'), c.get('accounting-alphaNextToNumber'), system(n, 'scientificFormats', z).get('standard'), c.get('standard-noCurrency')])
    c = system(n, 'decimalFormats', s)
    add('compact', [c.get(w, {}).get('decimalFormat', {}).get('1%s-count-%s' % ('0' * e, p)) for w in ['short', 'long'] for e in range(3, 15) for p in PLURAL])
    c = main('numbers-full', l, 'currencies')['numbers']['currencies']
    # A code instead of a symbol is said only where the parent has a symbol.
    up = all_[parent(l)] if parent(l) else [None] * 9999
    add('currencies', [None if v == k and not up[len(out) + 2 * CURRENCIES.index(k)] and not a else v for k in CURRENCIES for a, v in [('', c.get(k, {}).get('symbol')), ('n', c.get(k, {}).get('symbol-alt-narrow'))]])
    add('currencyNames', [c.get(k, {}).get('displayName') if k in ('USD', 'EUR', 'GBP', 'JPY', 'CNY', 'INR') else None for k in ('USD', 'EUR', 'GBP', 'JPY', 'CNY', 'INR')])
    u = main('units-full', l, 'units')['units']
    add('units', [u[w].get(k, {}).get('unitPattern-count-' + p) for k in UNITS for w in (['long', 'short', 'narrow'] if k.startswith('duration') else ['long', 'short']) for p in PLURAL])
    z = main('dates-full', l, 'timeZoneNames')['dates']['timeZoneNames']
    add('zones', [z.get('hourFormat'), z.get('gmtFormat'), z.get('gmtZeroFormat')])
    x = main('misc-full', l, 'characters')['characters']
    index = [''.join(y) for y in re.findall(r'\{([^}]*)\}|([^\s{}])', re.sub(r'\\(.)', r'\1', (x.get('index') or x.get('exemplarCharacters-type-index') or '[]')[1:-1]))]
    add('index', [' '.join(expand(index)) or None])
    x = main('misc-full', l, 'delimiters')['delimiters']
    add('quotes', [x['quotationStart'], x['quotationEnd'], x['alternateQuotationStart'], x['alternateQuotationEnd']])
    nm = main('localenames-full', l, 'languages').get('localeDisplayNames', {}).get('languages', {})
    add('languages', [nm.get(k) if nm.get(k) != k else None for k in LANGUAGES])
    return out
def expand(a):
    out = []; i = 0
    while i < len(a):
        if a[i] == '-' and out and i + 1 < len(a): out += [chr(c) for c in range(ord(out[-1]) + 1, ord(a[i + 1]) + 1)]; i += 2
        else: out.append(a[i]); i += 1
    return out

data = Pack(); all_ = {}
for l in sorted(names, key=lambda l: (depth(l), l)): all_[l] = [x or None for x in texts(l)]
size, blobs, sizes = 0, {}, {}
for l in names:
    mine = all_[l]; up = all_[parent(l)] if parent(l) else [None] * len(mine)
    out, skip, seen = [], 0, {}
    def flush():
        global skip
    for i, (a, b) in enumerate(zip(mine, up)):
        # Plural forms that are like the last one don't need a place.
        if a == b or a is None: skip += 1; continue
        while skip:
            n = min(skip, 8191); out.append('\x02' + chr(n & 127) + chr(n >> 7)); skip -= n
        if a in seen and len(a.encode()) > 2: out.append('\x03' + chr(seen[a] & 127) + chr(seen[a] >> 7))
        else: seen.setdefault(a, i); out.append(a + '\x01')
    blobs[l] = ''.join(out)
    # Nothing where the parent has something can't be said. It is harmless: such forms aren't asked for.
print(len(names), 'languages', len(all_['und']), 'texts', sum(len(b.encode()) for b in blobs.values()) // 1024, 'KB')
if '-v' in sys.argv:
    for n in ORDER:
        a, c = layout[n]; t = sum(len(x.encode()) for l in names for x, y in zip(all_[l][a:a + c], (all_[parent(l)] if parent(l) else [None] * 9999)[a:a + c]) if x and x != y)
        print('  ', n, a, c, t // 1024, 'KB')
    print(sorted(((len(b.encode()), l) for l, b in blobs.items()), reverse=True)[:12])

# Regions
week, times, cal = sup('weekData')['weekData'], sup('timeData')['timeData'], sup('calendarPreferenceData')['calendarPreferenceData']
money = {}
for r, v in sup('currencyData')['currencyData']['region'].items():
    c = [k for x in v for k, y in x.items() if '_from' in y and '_to' not in y and y.get('_tender') != 'false']
    if c and len(r) == 2: money[r] = c[-1] if len(c) == 1 or r not in ('PA', 'CL', 'CH', 'UY', 'BO', 'CO', 'MX', 'US', 'HT', 'BT', 'NA', 'LS', 'SV') else {'PA': 'PAB', 'CL': 'CLP', 'CH': 'CHF', 'UY': 'UYU', 'BO': 'BOB', 'CO': 'COP', 'MX': 'MXN', 'US': 'USD', 'HT': 'HTG', 'BT': 'BTN', 'NA': 'NAD', 'LS': 'LSL', 'SV': 'USD'}[r]
regions = sorted({r for r in list(week['firstDay']) + list(week['minDays']) + list(times) + list(cal) + list(money) + list(week['weekendStart']) if '-' not in r and '_' not in r})
def clock(t):
    'The usual hour, and what people say instead if that is another one.'
    return t['_preferred'] + (t['_allowed'].split()[0] if t['_allowed'].split()[0] != t['_preferred'] else '')
def region(r):
    first = DAYS.index(week['firstDay'].get(r, week['firstDay']['001'])); least = int(week['minDays'].get(r, week['minDays']['001']))
    a, b = DAYS.index(week['weekendStart'].get(r, 'sat')), DAYS.index(week['weekendEnd'].get(r, 'sun'))
    t = clock(times.get(r, times['001'])); c = cal.get(r, ['gregorian'])[0]
    return '%s %d%d%d%d%s%s%s' % (r, first, least, a, b, t, money.get(r, '---'), {'gregorian': 'g', 'persian': 'p', 'buddhist': 'b'}.get(c, 'g'))
data.text('regions', ';'.join(region(r) for r in regions))
data.text('hours', ';'.join('%s %s' % (k.replace('_', '-'), clock(v)) for k, v in sorted(times.items()) if '-' in k or '_' in k))
like = sup('likelySubtags')['likelySubtags']
data.text('likely', ';'.join('%s %s' % (l, like[l].split('-', 1)[1]) for l in sorted({l.split('-')[0] for l in names} | {l for l in names if re.search('-[A-Z][a-z]{3}$', l)} | {'zh-Hant', 'zh-TW', 'zh-HK', 'zh-MO'}) if l in like))
parts = sup('dayPeriods')['dayPeriodRuleSet']
def hours(r):
    out = []
    for k, v in sorted(r.items(), key=lambda x: '_at' not in x[1]):
        if k not in PERIODS: continue
        out.append('%d:%s' % (PERIODS.index(k), v['_at'][:2]) if '_at' in v else '%d:%s-%s' % (PERIODS.index(k), v['_from'][:2], v['_before'][:2]))
    return ' '.join(out)
data.text('dayParts', ';'.join('%s %s' % (l, hours(parts[l])) for l in sorted(parts) if l in {x.split('-')[0] for x in names}))
frac = sup('currencyData')['currencyData']['fractions']
data.text('fractions', ';'.join('%s %s' % (k, v['_digits']) for k, v in sorted(frac.items()) if v['_digits'] != '2' and k != 'DEFAULT'))
ns = sup('numberingSystems')['numberingSystems']
used = {all_[l][layout['digits'][0]] for l in names} | {'arab', 'arabext', 'deva', 'beng', 'mymr', 'thai', 'khmr', 'laoo', 'tibt'}
data.text('systems', ';'.join('%s %s' % (k, ns[k]['_digits']) for k in sorted(x for x in used if x) if ns[k]['_type'] == 'numeric'))
data.text('skeletons', ' '.join(skeletons)); data.text('intervals', ' '.join(intervals)); data.text('currencies', ' '.join(CURRENCIES)); data.text('languages', ' '.join(LANGUAGES))
data.text('parents', ';'.join('%s %s' % (l, parent(l)) for l in names if l != 'und' and parent(l) != (l.rsplit('-', 1)[0] if '-' in l else 'und')))
data.constants(count=len(all_['und']))
for l in names: data.blob(l, blobs[l])

# ---- plural forms, as code
def rule(text):
    text = text.split('@')[0].strip()
    if not text: return 'true'
    ors = []
    for o in text.split(' or '):
        ands = []
        for a in o.split(' and '):
            m = re.match(r'([nivftce])(?: % (\d+))? (!?=) (.+)$', a.strip()); v, mod, op, r = m.groups()
            if v in 'ce': x = '0'
            else: x = v
            if mod: x = 'rest(n, %s)' % mod if v == 'n' else '%s %% %s' % (x, mod)
            tests = []
            for y in r.split(','):
                y = y.strip()
                if '..' in y:
                    p, q = y.split('..'); tests.append('%s(%s, %s...%s)' % ('within', x, p, q) if v == 'n' else '(%s...%s).contains(%s)' % (p, q, x))
                else: tests.append('%s == %s' % (x, y))
            t = ' || '.join(tests)
            ands.append(('!(%s)' % t if len(tests) > 1 or op == '!=' and not re.match(r'^[^=]+ == \d+$', t) else t.replace('==', '!=')) if op == '!=' else '(%s)' % t if len(tests) > 1 else t)
        ors.append(' && '.join(ands))
    return ' || '.join('(%s)' % x if ' && ' in x and len(ors) > 1 else x for x in ors)
def plural(name, table):
    sets = {}
    bases = {l.split('-')[0] for l in names} | {'pt-PT'}
    for l, r in table.items():
        if l not in bases: continue
        code = tuple((k.split('-')[-1], rule(v)) for k, v in r.items() if not k.endswith('other'))
        sets.setdefault(code, []).append(l)
    o = ['    /// The number of the rules of a language.', '    static func %sRule(_ language: String) -> Int {' % name, '        switch language {']
    rules = [(code, ls) for code, ls in sorted(sets.items(), key=lambda x: x[1]) if code]
    for k, (code, ls) in enumerate(rules): o.append('        case %s: %d' % (', '.join('"%s"' % x for x in sorted(ls)), k + 1))
    o += ['        default: 0', '        }', '    }', '    static func %s(_ rule: Int, n: Double, i: Int, v: Int, f: Int, t: Int) -> Locale.Plural {' % name, '        switch rule {']
    for r, (code, ls) in enumerate(rules):
        o.append('        case %d:' % (r + 1))
        for k, c in code: o.append('            if %s { return .%s }' % (c, k))
    o += ['        default: break', '        }', '        return .other', '    }']
    return '\n'.join(o)
data.lines.append(plural('cardinal', sup('plurals')['plurals-type-cardinal']))
data.lines.append(plural('ordinal', load('core', 'supplemental', 'ordinals.json')['supplemental']['plurals-type-ordinal']))
data.lines.append("""    private static func rest(_ n: Double, _ m: Double) -> Double { n - (n / m).rounded(.down) * m }
    private static func within(_ n: Double, _ r: ClosedRange<Double>) -> Bool { r.contains(n) && n == n.rounded(.down) }""")
# ---- where the texts are
o = ['    /// Where the texts of a kind begin.', '    enum At {']
for n in ORDER: o.append('        static let %s = %d' % (n, layout[n][0]))
data.lines.append('\n'.join(o + ['    }']))
data.write(target, 'LocaleData', "Texts of languages, from Unicode's CLDR 49.")
