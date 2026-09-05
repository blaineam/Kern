#!/usr/bin/env python3
"""Compile Kern's word list into a minimized DAWG binary.

Input:  Resources/Dictionary/enable1.txt, minus every subtraction list beside it:
          Exclusions.txt          family-friendly guarantee
          Undefined.txt           no entry in the device dictionary — the
                                  player taps the word and gets nothing
          ForeignInflections.txt  BANI, KRONOR: real in a dictionary, but only
                                  as a foreign coin's plural
        The last two are written by Tools/dictionary_audit.swift.
Output: KernCore/Sources/KernCore/Resources/kern.dawg

Binary format (little-endian), read by KernKit/Dictionary.swift:
  header:  "KDWG" | UInt32 version=1 | UInt32 nodeCount | UInt32 rootIndex
  nodes:   nodeCount * UInt32, one packed node each:
             bits 0..4   letter (a=0 … z=25)
             bit  5      isWordEnd
             bit  6      isLastSibling
             bits 7..31  firstChildIndex (0 = no children)
  A node's children are a contiguous sibling run starting at firstChildIndex and
  ending at the sibling with isLastSibling set. Root's children start at rootIndex.

Words: lowercase a–z only, length 3…15. The DAWG is fully minimized (bottom-up
hash-consing), then verified by re-reading the emitted binary: every input word
must be found and a sample of mutated non-words rejected.
"""
import hashlib, random, struct, sys, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "Resources/Dictionary/enable1.txt")
DICT = os.path.join(ROOT, "Resources/Dictionary")
EXCL_FILES = ("Exclusions.txt", "Undefined.txt", "ForeignInflections.txt")
OUT = os.path.join(ROOT, "KernCore/Sources/KernCore/Resources/kern.dawg")

MIN_LEN, MAX_LEN = 3, 15


def load_words():
    excl = set()
    for name in EXCL_FILES:
        path = os.path.join(DICT, name)
        if not os.path.exists(path):
            continue
        with open(path) as f:
            excl |= {w.strip().lower() for w in f if w.strip() and not w.startswith("#")}
    words = []
    with open(SRC) as f:
        for line in f:
            w = line.strip().lower()
            if MIN_LEN <= len(w) <= MAX_LEN and w.isalpha() and w.isascii() and w not in excl:
                words.append(w)
    return sorted(set(words)), excl


class Node:
    __slots__ = ("children", "eow", "_sig", "index")

    def __init__(self):
        self.children = {}  # letter -> Node
        self.eow = False
        self._sig = None
        self.index = None

    def signature(self):
        if self._sig is None:
            parts = [b"1" if self.eow else b"0"]
            for ch in sorted(self.children):
                parts.append(ch.encode())
                parts.append(self.children[ch].signature())
            self._sig = hashlib.blake2b(b"|".join(parts), digest_size=16).digest()
        return self._sig


def build_trie(words):
    root = Node()
    for w in words:
        n = root
        for ch in w:
            n = n.children.setdefault(ch, Node())
        n.eow = True
    return root


def minimize(root):
    registry = {}

    def visit(node):
        for ch in list(node.children):
            node.children[ch] = visit(node.children[ch])
        sig = node.signature()
        if sig in registry:
            return registry[sig]
        registry[sig] = node
        return node

    for ch in list(root.children):
        root.children[ch] = visit(root.children[ch])
    return root, len(registry)


def serialize(root):
    """Assign indices to sibling runs (children of each unique node), emit packed nodes."""
    nodes = []          # packed UInt32s, index 0 reserved as null (no children sentinel)
    nodes.append(0)
    run_index = {}      # id-of-parent-node -> first child index

    def emit_run(node):
        key = id(node)
        if key in run_index:
            return run_index[key]
        letters = sorted(node.children)
        if not letters:
            run_index[key] = 0
            return 0
        start = len(nodes)
        run_index[key] = start
        nodes.extend([None] * len(letters))          # reserve the contiguous run first
        for i, ch in enumerate(letters):
            child = node.children[ch]
            child_first = emit_run(child)
            packed = (ord(ch) - 97) | (0x20 if child.eow else 0) \
                     | (0x40 if i == len(letters) - 1 else 0) | (child_first << 7)
            nodes[start + i] = packed
        return start

    sys.setrecursionlimit(100000)
    root_index = emit_run(root)
    assert all(n is not None for n in nodes)
    return nodes, root_index


def write_binary(nodes, root_index):
    with open(OUT, "wb") as f:
        f.write(b"KDWG")
        f.write(struct.pack("<III", 1, len(nodes), root_index))
        f.write(struct.pack(f"<{len(nodes)}I", *nodes))


class Reader:
    """Independent re-reader used only for verification."""

    def __init__(self, path):
        with open(path, "rb") as f:
            data = f.read()
        assert data[:4] == b"KDWG"
        _, count, self.root = struct.unpack_from("<III", data, 4)
        self.nodes = struct.unpack_from(f"<{count}I", data, 16)

    def contains(self, word):
        run = self.root
        for pos, ch in enumerate(word):
            if run == 0:
                return False
            target = ord(ch) - 97
            i = run
            while True:
                n = self.nodes[i]
                if (n & 0x1F) == target:
                    if pos == len(word) - 1:
                        return bool(n & 0x20)
                    run = n >> 7
                    break
                if n & 0x40:
                    return False
                i += 1
        return False


def main():
    words, excl = load_words()
    print(f"words in: {len(words)} (excluded: {len(excl)})")
    root = build_trie(words)
    root, unique = minimize(root)
    nodes, root_index = serialize(root)
    write_binary(nodes, root_index)
    size = os.path.getsize(OUT)
    print(f"dawg: {len(nodes)} packed nodes ({unique} unique subtrees), {size/1024:.0f} KB -> {OUT}")

    r = Reader(OUT)
    missing = [w for w in words if not r.contains(w)]
    assert not missing, f"VERIFY FAIL: {len(missing)} words missing, e.g. {missing[:5]}"
    rng = random.Random(1887)  # the year the Linotype went commercial
    false_hits = []
    wordset = set(words)
    for _ in range(5000):
        w = list(rng.choice(words))
        w[rng.randrange(len(w))] = chr(97 + rng.randrange(26))
        m = "".join(w)
        if m not in wordset and r.contains(m):
            false_hits.append(m)
    assert not false_hits, f"VERIFY FAIL: false positives {false_hits[:5]}"
    for probe, want in [("kern", True), ("kerning", True), ("keming", False), ("zzzz", False),
                        ("rain", True), ("banning", True), ("oxen", True),
                        ("uns", False), ("oxes", False), ("bani", False)]:
        assert r.contains(probe) == want, probe
    print(f"verify: all {len(words)} words found, 5000 mutations clean, probes ok")


if __name__ == "__main__":
    main()
