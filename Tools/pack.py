"""Tables as texts. A text is the one kind of constant that Swift puts into a program as it is, however long, and that can be read without
unsafe code. Each byte carries 7 bits, so that every table is valid UTF-8."""

def escape(s):
    out = []
    for c in s:
        o = ord(c)
        if c in '"\\': out.append('\\' + c)
        elif c == '\n': out.append('\\n')
        elif c == '\t': out.append('\\t')
        elif c == '\r': out.append('\\r')
        elif c == '\0': out.append('\\0')
        elif o < 32 or o == 127 or 0x80 <= o < 0xA1 or 0x2000 <= o <= 0x206F or o == 0xFEFF or o == 0xAD or o == 0x61C: out.append('\\u{%x}' % o)
        else: out.append(c)
    return ''.join(out)
def pack(units):
    out = []
    for u in units:
        assert 0 <= u < 1 << 21, u
        out += [chr(u & 127), chr(u >> 7 & 127), chr(u >> 14)]
    return ''.join(out)

class Pack:
    def __init__(self): self.lines, self.names, self.size = [], [], 0
    def units(self, name, u):
        if u: self.size += len(u) * 3; self.lines.append('    static let %s = "%s"' % (name, escape(pack(u))))
    def text(self, name, s): self.size += len(s.encode()); self.lines.append('    static let %s = "%s"' % (name, escape(s)))
    def constants(self, **k):
        for n, v in k.items(): self.lines.append('    static let %s: UInt32 = %d' % (n, v))
    def language(self, label, u, reorder):
        n = 'of' + ''.join(x[:1].upper() + x[1:] for x in label.replace('/', '-').split('-')); self.names.append((label, n, ' '.join(reorder))); self.units(n, u)
    def blob(self, label, s):
        self.size += len(s.encode()); self.blobs = getattr(self, 'blobs', []); n = 'in' + ''.join(x[:1].upper() + x[1:] for x in label.split('-'))
        self.blobs.append((label, n)); self.lines.append('    static let %s = "%s"' % (n, escape(s)))
    def write(self, path, name, about):
        with open(path, 'w') as f:
            f.write('// Made by Tools. Don\'t edit it.\n// %s\n// © Unicode, Inc., see NOTICE.\n\nenum %s {\n' % (about, name) + '\n'.join(self.lines) + '\n')
            if self.names:
                f.write('    /// The rules of a language, and the scripts that come first in it.\n    static func rules(_ name: String) -> (units: String, scripts: String)? {\n        switch name {\n')
                for l, n, r in self.names: f.write('        case "%s": (%s, "%s")\n' % (l, n, r))
                f.write('        default: nil\n        }\n    }\n')
            if getattr(self, 'blobs', None):
                f.write('    static func texts(_ name: String) -> String? {\n        switch name {\n')
                for l, n in self.blobs: f.write('        case "%s": %s\n' % (l, n))
                f.write('        default: nil\n        }\n    }\n')
            f.write('}\n')
        print(path, self.size // 1024, 'KB of tables')
