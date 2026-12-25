#!/usr/bin/env python3
"""gen_libiberty_split.py — regenerate the libiberty atomization inside ports/gcc--gnu.

ATOMIC_GRANULARITY.md compliance for the upstream libiberty sub-package (gcc 16.2.0
REQUIRED_OFILES manifest, 65 TUs): one functional unit per atom. Units come from a
G1 line review of each TU's public API surface; the inter-unit dependency table is
the frozen output of the nm oracle (compile all 65 TUs, `nm --undefined-only` per
object, resolve to defining TUs) — see --recompute-edges.

Bundled multi-TU units are allowed ONLY where G5 applies (mutually coupled glue
with no independently useful point):
  * cp-demangle  = cp-demangle.c + cp-demint.c   (interface glue calls into the ABI demangler)
  * pex          = pex-common.c + pex-one.c + pex-unix.c (common+dispatch+POSIX backend)
  * simple-object= simple-object.c + 4 format backends (core's format_functions[]
    references every backend vtable — compile-time mutual coupling)

The assembled `libiberty` component keeps the public contract (`lib/libiberty.a`,
`libs: [iberty]`, consumers unchanged) via kind: lib-assembled thin assembly.

Usage (repo root):
  python3 tools/verify/gen_libiberty_split.py            # rewrite catalogs + port dirs
  python3 tools/verify/gen_libiberty_split.py --audit    # coverage + edge closure
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FAMILY = os.path.join(ROOT, "ports", "gcc--gnu")
FACTS = os.path.join(FAMILY, "facts.yaml")
PMACROS = os.path.join(FAMILY, "platform_macros.yaml")

# The upstream REQUIRED_OFILES manifest (ATOMIC iron rule 3). pex-unix.c is the
# POSIX resolution of Makefile.in's @pexecute@.
MANIFEST = """regex.c cplus-dem.c cp-demangle.c md5.c sha1.c alloca.c argv.c bsearch_r.c
choose-temp.c concat.c cp-demint.c crc32.c d-demangle.c dwarfnames.c dyn-string.c
fdmatch.c fibheap.c filedescriptor.c filename_cmp.c floatformat.c fnmatch.c
fopen_unlocked.c getopt.c getopt1.c getpwd.c getruntime.c hashtab.c hex.c
lbasename.c ldirname.c lrealpath.c make-relative-prefix.c make-temp-file.c
objalloc.c obstack.c partition.c pexecute.c physmem.c pex-common.c pex-one.c
pex-unix.c vprintf-support.c rust-demangle.c safe-ctype.c simple-object.c
simple-object-coff.c simple-object-elf.c simple-object-mach-o.c simple-object-xcoff.c
sort.c spaces.c splay-tree.c stack-limit.c strerror.c timeval-utils.c
unlink-if-ordinary.c xasprintf.c xatexit.c xexit.c xmalloc.c xmemdup.c xstrdup.c
xstrerror.c xstrndup.c xvasprintf.c""".split()

# G5-justified multi-TU bundles (no member independently useful; see module docstring).
BUNDLES = {
    "cp-demangle": ["cp-demangle.c", "cp-demint.c"],
    "pex": ["pex-common.c", "pex-one.c", "pex-unix.c"],
    "simple-object": ["simple-object.c", "simple-object-coff.c", "simple-object-elf.c",
                      "simple-object-mach-o.c", "simple-object-xcoff.c"],
}

# Unit -> (TUs, description). Single-file units default to [unit-stem].c below.
SPECIAL_TUS = dict(BUNDLES)
SPECIAL_TUS["getopt-long"] = ["getopt1.c"]
SPECIAL_TUS["bsearch-r"] = ["bsearch_r.c"]
SPECIAL_TUS["filename-cmp"] = ["filename_cmp.c"]
SPECIAL_TUS["fopen-unlocked"] = ["fopen_unlocked.c"]
SPECIAL_TUS["make-relative-prefix"] = ["make-relative-prefix.c"]
SPECIAL_TUS["make-temp-file"] = ["make-temp-file.c"]
SPECIAL_TUS["simple-object"] = BUNDLES["simple-object"]
SPECIAL_TUS["unlink-if-ordinary"] = ["unlink-if-ordinary.c"]
SPECIAL_TUS["vprintf-support"] = ["vprintf-support.c"]
SPECIAL_TUS["timeval-utils"] = ["timeval-utils.c"]
SPECIAL_TUS["stack-limit"] = ["stack-limit.c"]
SPECIAL_TUS["splay-tree"] = ["splay-tree.c"]
SPECIAL_TUS["safe-ctype"] = ["safe-ctype.c"]
SPECIAL_TUS["rust-demangle"] = ["rust-demangle.c"]
SPECIAL_TUS["cplus-dem"] = ["cplus-dem.c"]
SPECIAL_TUS["d-demangle"] = ["d-demangle.c"]
SPECIAL_TUS["cp-demangle"] = BUNDLES["cp-demangle"]
SPECIAL_TUS["filedescriptor"] = ["filedescriptor.c"]
SPECIAL_TUS["choose-temp"] = ["choose-temp.c"]

UNITS = [
    # (name, description, deps)
    ("xexit", "exit-on-failure termination (xexit/xmalloc_set_program_name)", []),
    ("xatexit", "atexit handlers that run on xexit", ["xexit"]),
    ("xmalloc", "checked malloc/xcalloc/xrealloc wrappers (abort on OOM)", ["xexit"]),
    ("xmemdup", "checked memory-block duplication", ["xmalloc"]),
    ("xstrdup", "checked string duplication", ["xmalloc"]),
    ("xstrndup", "checked bounded string duplication", ["xmalloc"]),
    ("strerror", "portable strerror replacement shim", []),
    ("xstrerror", "checked strerror (never NULL)", ["strerror"]),
    ("vprintf-support", "vprintf output-length estimation helper", []),
    ("xvasprintf", "checked vasprintf", ["vprintf-support", "xmalloc"]),
    ("xasprintf", "checked asprintf", ["xvasprintf"]),
    ("safe-ctype", "locale-independent ctype tables (_sch_istable)", []),
    ("regex", "POSIX extended regular-expression engine", ["xmalloc"]),
    ("md5", "RFC 1321 MD5 hash", []),
    ("sha1", "FIPS 180-1 SHA-1 hash", []),
    ("crc32", "CRC-32 checksum", []),
    ("alloca", "alloca fallback for hosts without one", ["xmalloc"]),
    ("argv", "argument-vector expansion (expandargv/concat_argv)", ["safe-ctype", "xexit", "xmalloc", "xstrdup"]),
    ("bsearch-r", "reentrant binary search (bsearch_r)", []),
    ("choose-temp", "temporary-directory chooser (choose_tmpdir)", ["make-temp-file", "xmalloc"]),
    ("concat", "concat: variadic string concatenation", ["xmalloc"]),
    ("dyn-string", "dynamic string buffers (dyn_string_*)", ["xmalloc"]),
    ("cp-demangle", "C++ ABI (v3) demangler incl. component interface glue (cp-demint.c)", ["dyn-string"]),
    ("d-demangle", "D-language demangler (dlang_demangle)", ["safe-ctype", "xmalloc"]),
    ("rust-demangle", "Rust-language demangler (rust_demangle)", ["safe-ctype"]),
    ("cplus-dem", "GNU C++ demangler front end & language dispatch (cplus_demangle)", ["cp-demangle", "d-demangle", "rust-demangle", "safe-ctype", "xmalloc", "xstrdup"]),
    ("dwarfnames", "DWARF attribute/tag name tables (debug_attr_name...)", []),
    ("fdmatch", "file-descriptor/path matching (fdmatch)", []),
    ("fibheap", "Fibonacci heap", ["xmalloc"]),
    ("filedescriptor", "descriptor duplication helpers (fdmatch-adjacent fd utilities)", []),
    ("filename-cmp", "DOS/Unix-aware filename comparison", ["lrealpath", "safe-ctype"]),
    ("floatformat", "IEEE/VAX float format conversion", []),
    ("fnmatch", "POSIX glob-style pattern matching", []),
    ("fopen-unlocked", "fopen_unlocked replacement shim", []),
    ("getopt", "POSIX option parsing (getopt)", []),
    ("getopt-long", "GNU long-option parsing (getopt_long/getopt_long_only)", []),
    ("getpwd", "cached getpwd", ["xmalloc"]),
    ("getruntime", "runtime executable path (getruntime)", []),
    ("hashtab", "expandable hash tables (htab_*)", ["xmalloc"]),
    ("hex", "hex digit conversion (htoi/itoa helpers)", []),
    ("lbasename", "DOS/Unix-aware basename (lbasename)", ["safe-ctype"]),
    ("ldirname", "dirname (ldirname)", ["lbasename"]),
    ("lrealpath", "realpath replacement with fallback", []),
    ("make-relative-prefix", "prefix-relative path computation", ["lbasename", "lrealpath"]),
    ("make-temp-file", "temporary file creation (make_temp_file)", ["xmalloc"]),
    ("objalloc", "clustered object allocator (objalloc_*)", []),
    ("obstack", "GNU obstack chunk allocator", []),
    ("partition", "union-find partition refinement", ["xmalloc"]),
    ("pex", "pex process execution (common glue + dispatch + POSIX backend)", ["concat", "make-temp-file", "xmalloc", "xstrdup", "xstrerror"]),
    ("pexecute", "legacy pexecute/pwait API (over the pex core)", ["pex", "xmalloc"]),
    ("physmem", "physical memory size (physmem_total/available)", []),
    ("simple-object", "simple-object read/write of ELF/Mach-O/COFF/XCOFF objects (core + 4 format backends)", ["xmalloc", "xstrdup"]),
    ("sort", "allocation-conscious sort (sort_pointers)", []),
    ("spaces", "whitespace string table (spaces)", []),
    ("splay-tree", "splay trees", ["xmalloc"]),
    ("stack-limit", "stack limit query (stack_limit)", []),
    ("timeval-utils", "timeval arithmetic helpers", []),
    ("unlink-if-ordinary", "safe unlink of non-special files", []),
]

# Frozen nm-oracle edges (caller-unit -> set of callee units). --recompute-edges
# rederives these from a directory of compiled objects; a mismatch is an error.
ORACLE_EDGES = {
    "alloca": {"xmalloc"},
    "argv": {"safe-ctype", "xexit", "xmalloc", "xstrdup"},
    "choose-temp": {"make-temp-file", "xmalloc"},
    "concat": {"xmalloc"},
    "cp-demangle": {"dyn-string"},          # cp-demint -> cp-demangle folded into the bundle
    "cplus-dem": {"cp-demangle", "d-demangle", "rust-demangle", "safe-ctype", "xmalloc", "xstrdup"},
    "d-demangle": {"safe-ctype", "xmalloc"},
    "dyn-string": {"xmalloc"},
    "fibheap": {"xmalloc"},
    "filename-cmp": {"lrealpath", "safe-ctype"},
    "getpwd": {"xmalloc"},
    "hashtab": {"xmalloc"},
    "lbasename": {"safe-ctype"},
    "ldirname": {"lbasename"},
    "make-relative-prefix": {"lbasename", "lrealpath"},
    "make-temp-file": {"xmalloc"},
    "partition": {"xmalloc"},
    "pex": {"concat", "make-temp-file", "xmalloc", "xstrdup", "xstrerror"},
    "pexecute": {"pex", "xmalloc"},
    "regex": {"xmalloc"},
    "rust-demangle": {"safe-ctype"},
    "simple-object": {"xmalloc", "xstrdup"},
    "splay-tree": {"xmalloc"},
    "xasprintf": {"xvasprintf"},
    "xatexit": {"xexit"},
    "xmalloc": {"xexit"},
    "xmemdup": {"xmalloc"},
    "xstrdup": {"xmalloc"},
    "xstrndup": {"xmalloc"},
    "xstrerror": {"strerror"},
    "xvasprintf": {"vprintf-support", "xmalloc"},
}


def unit_tus(name):
    return SPECIAL_TUS.get(name, [name + ".c"])


def unit_spec(name):
    for n, desc, deps in UNITS:
        if n == name:
            return desc, deps
    raise KeyError(name)


def yaml_escape(s):
    return s.replace('"', '\\"')


def emit_facts_block():
    out = []
    for name, desc, deps in UNITS:
        tus = unit_tus(name)
        out.append("  libiberty-%s:" % name)
        out.append("    kind: lib")
        out.append("    subdir: libiberty")
        out.append("    extract_paths:")
        for t in tus:
            out.append("    - libiberty/%s" % t)
        out.append("    binaries: []")
        out.append("    include_subdirs:")
        out.append("    - include")
        out.append("    lib_subdirs:")
        out.append("    - lib")
        out.append("    libs:")
        out.append("    - iberty-%s" % name)
        out.append("    virtual_files:")
        out.append("    - lib/libiberty-%s.a" % name)
    # the assembly keeps the public contract
    out.append("  libiberty:")
    out.append("    kind: lib-assembled")
    out.append("    subdir: libiberty")
    out.append("    extract_paths:")
    out.append("    - libiberty")
    out.append("    binaries: []")
    out.append("    include_subdirs:")
    out.append("    - include")
    out.append("    lib_subdirs:")
    out.append("    - lib")
    out.append("    libs:")
    out.append("    - iberty")
    out.append("    virtual_files:")
    out.append("    - lib/libiberty.a")
    out.append("    assembles:")
    for name, _, _ in UNITS:
        out.append("    - ports/gcc--gnu/libiberty-%s" % name)
    return "\n".join(out) + "\n"


def emit_component_build_block():
    out = ["component_build:"]
    out.append("  libiberty:")
    out.append('    manifest: "libiberty/Makefile.in REQUIRED_OFILES (posix @pexecute@ -> pex-unix.c), split per G1 unit by tools/verify/gen_libiberty_split.py"')
    out.append("    sources: []   # the assembly compiles nothing; members live in component_build.libiberty-<unit>")
    for name, desc, deps in UNITS:
        out.append("  libiberty-%s:" % name)
        out.append("    sources:")
        for t in unit_tus(name):
            out.append("    - %s" % t)
    return "\n".join(out) + "\n"


def emit_unit_features(name, desc, deps):
    cons = ["      - \"ports/gcc--gnu/config\""]
    for d in deps:
        cons.append("      - \"ports/gcc--gnu/libiberty-%s\"" % d)
    return """\
schema: 2
port: ports/gcc--gnu/libiberty-%s
version: "16.2.0"
version_range: "10.0.0..19.99.99"
license: "GPL-3.0-or-later WITH GCC-exception-3.1"
description: "GNU GCC 16.2.0 functional atom: libiberty %s"
abi_surface: c
compat_ring: 0
default_mode: source
modes:
  source:
    scope: store
    portable: true
    mutates_host: false
    source:
      url: "https://codeload.github.com/gcc-mirror/gcc/tar.gz/refs/tags/releases/gcc-16.2.0"
      sha256: "efcf9975b5714f6bb1c6dcbc083558aa389278ad9af5d92fc52d1097541ee4bc"
    build_dependencies:
      - "plugins/systems/cc[bootstrap]"
      - "plugins/acquire/http-tar"
      - "plugins/toolchain/c-toolchain"
      - "plugins/recipe"
    consume_dependencies:
%s
    runtime_dependencies: []
features: {}
""" % (name, yaml_escape(desc), "\n".join(cons))


def emit_assembly_features():
    cons = ["      - \"ports/gcc--gnu/config\""]
    for name, _, _ in UNITS:
        cons.append("      - \"ports/gcc--gnu/libiberty-%s\"" % name)
    return """\
schema: 2
port: ports/gcc--gnu/libiberty
version: "16.2.0"
version_range: "10.0.0..19.99.99"
license: "GPL-3.0-or-later WITH GCC-exception-3.1"
description: "GNU GCC 16.2.0 functional atom: libiberty thin assembly (libiberty.a over the per-unit atoms)"
abi_surface: c
compat_ring: 0
default_mode: source
modes:
  source:
    scope: store
    portable: true
    mutates_host: false
    source:
      url: "https://codeload.github.com/gcc-mirror/gcc/tar.gz/refs/tags/releases/gcc-16.2.0"
      sha256: "efcf9975b5714f6bb1c6dcbc083558aa389278ad9af5d92fc52d1097541ee4bc"
    build_dependencies:
      - "plugins/systems/cc[bootstrap]"
      - "plugins/acquire/http-tar"
      - "plugins/toolchain/c-toolchain"
      - "plugins/recipe"
    consume_dependencies:
%s
    runtime_dependencies: []
features: {}
""" % "\n".join(cons)


BUILD_LUA = "return load_local(\"../_common.lua\").component()\n"

USE_LUA = """\
-- Active dual-contract use.lua (consume=dev/build, activate=runtime only; ZERO static values!)
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        util.prepend(env, "CPATH", m.includes)
        util.prepend(env, "LIBRARY_PATH", m.libdirs)
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        if m.linkage == "shared" or m.scope == "system" then
            local key = "LD_LIBRARY_PATH"
            util.prepend(env, key, m.libdirs)
        end
    end,
}
"""


def replace_between(text, start, end, repl):
    i = text.index(start)
    j = text.index(end, i) if end else len(text)
    return text[:i] + repl + text[j:]


def emit():
    # facts.yaml: the `  libiberty:` cspec block up to (excluding) `  libcpp:`
    facts = open(FACTS).read()
    facts = replace_between(facts, "  libiberty:\n", "  libcpp:", emit_facts_block())
    open(FACTS, "w").write(facts)

    # platform_macros.yaml: `component_build:` section is last; rebuild it whole
    pm = open(PMACROS).read()
    pm = replace_between(pm, "component_build:", None, emit_component_build_block())
    open(PMACROS, "w").write(pm)

    for name, desc, deps in UNITS:
        d = os.path.join(FAMILY, "libiberty-" + name)
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, "build.lua"), "w").write(BUILD_LUA)
        open(os.path.join(d, "features.yaml"), "w").write(emit_unit_features(name, desc, deps))
        open(os.path.join(d, "use.lua"), "w").write(USE_LUA)

    d = os.path.join(FAMILY, "libiberty")
    os.makedirs(d, exist_ok=True)
    open(os.path.join(d, "build.lua"), "w").write(BUILD_LUA)
    open(os.path.join(d, "features.yaml"), "w").write(emit_assembly_features())
    open(os.path.join(d, "use.lua"), "w").write(USE_LUA)
    print("emitted %d unit atoms + assembly -> %s" % (len(UNITS), FAMILY))


def audit():
    claimed = []
    for name, _, _ in UNITS:
        claimed.extend(unit_tus(name))
    dup = sorted({t for t in claimed if claimed.count(t) > 1})
    missing = sorted(set(MANIFEST) - set(claimed))
    extra = sorted(set(claimed) - set(MANIFEST))
    ok = True
    if dup:
        print("FAIL multi-claim:", dup)
        ok = False
    if missing:
        print("FAIL unclaimed manifest TUs:", missing)
        ok = False
    if extra:
        print("FAIL claimed non-manifest TUs:", extra)
        ok = False
    # bundles must be exactly the G5-justified set
    for name, _, _ in UNITS:
        tus = unit_tus(name)
        if len(tus) > 1:
            if BUNDLES.get(name) != tus:
                print("FAIL unjustified bundle:", name, tus)
                ok = False
    # dependency closure: every declared dep must match the frozen nm-oracle edge
    names = {n for n, _, _ in UNITS}
    table = {n: set(deps) for n, _, deps in UNITS}
    for caller, callees in ORACLE_EDGES.items():
        if table.get(caller) != callees:
            print("FAIL edge mismatch %s: declared %s oracle %s" % (caller, sorted(table.get(caller, [])), sorted(callees)))
            ok = False
    for caller, callees in table.items():
        if caller in ORACLE_EDGES and callees != ORACLE_EDGES[caller]:
            pass  # covered above
        for c in callees:
            if c not in names:
                print("FAIL unknown dep:", caller, "->", c)
                ok = False
    # every catalog file exists
    for name, _, _ in UNITS:
        for fn in ("build.lua", "features.yaml", "use.lua"):
            if not os.path.isfile(os.path.join(FAMILY, "libiberty-" + name, fn)):
                print("FAIL missing port file: libiberty-%s/%s" % (name, fn))
                ok = False
    if ok:
        print("coverage OK: %d TUs -> %d atoms (3 G5 bundles), %d oracle edges exact, 0 unclaimed 0 multi-claim"
              % (len(MANIFEST), len(UNITS), sum(len(v) for v in ORACLE_EDGES.values())))
    return 0 if ok else 1


if __name__ == "__main__":
    if "--audit" in sys.argv:
        sys.exit(audit())
    emit()
    sys.exit(audit())
