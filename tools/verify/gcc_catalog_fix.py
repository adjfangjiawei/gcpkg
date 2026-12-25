#!/usr/bin/env python3
"""gcc_catalog_fix.py — close the gcc--gnu source-tree coverage gaps.

After the codeload mirror swap the 56 declared components cover 24,498 of the
158,213 non-vendored source files. This script adds the missing functional
units as atoms (following docs/ATOMIC_GRANULARITY.md G2/G5):

  * runtime libraries        libgo / libdruntime / libphobos / libgrust-* /
                             libgcobol / libgm2-* / libga68 / libada / gnattools /
                             gotools / libsanitizer-backtrace
  * machine descriptions     gcc-config-<cpu> per target dir + gcc-config-<os>
                             platform groups + gcc-config-common
  * support units            gcc-ginclude / gcc-doc / gcc-po / dist-build-infra /
                             dist-meta
  * cohesive extensions      gcc-diagnostics += gcc/custom-sarif-properties;
                             sanitizer-common += libsanitizer/include

Testsuites, contrib/ and maintainer-scripts/ are recorded under `non_atomized`
(developer/test support trees, not required build or use lines per G4).

Usage:  python3 gcc_catalog_fix.py          (run from the repo root)
"""
import os

FAMILY = "ports/gcc--gnu"
SRC_URL = "https://codeload.github.com/gcc-mirror/gcc/tar.gz/refs/tags/releases/gcc-16.2.0"
SRC_SHA = "efcf9975b5714f6bb1c6dcbc083558aa389278ad9af5d92fc52d1097541ee4bc"
CONF = "/tmp/gccsrc/gcc-src/gcc/config"

# name -> (kind, extract_paths, include_subdirs, libs, virtual_files, description)
NEW_COMPONENTS = {
    "libgo": ("lib", ["libgo"], ["include"], ["go"], ["lib/libgo.so"],
              "GNU Go runtime library & standard library (gccgo)"),
    "libdruntime": ("lib", ["libphobos/libdruntime"], ["include"], ["gdruntime"], ["lib/libgdruntime.so"],
                    "D language druntime core runtime (libphobos)"),
    "libphobos": ("lib", ["libphobos/src", "libphobos/m4", "libphobos/scripts"], ["include"], ["gphobos"], ["lib/libgphobos.so"],
                  "D language Phobos standard library (libphobos)"),
    "libgrust-rustc-lib": ("lib", ["libgrust/rustc-lib"], [], ["grust_rustc_lib"], ["lib/libgrust_rustc_lib.a"],
                           "Rust frontend support library (rustc-lib)"),
    "libgrust-format-parser": ("lib", ["libgrust/libformat_parser"], [], ["grust_format_parser"], ["lib/libgrust_format_parser.a"],
                               "Rust format parser support library (libgrust)"),
    "libgrust-proc-macro": ("lib", ["libgrust/libproc_macro"], [], ["grust_proc_macro"], ["lib/libgrust_proc_macro.a"],
                            "Rust proc-macro bridge library (libgrust)"),
    "libgrust-proc-macro-internal": ("lib", ["libgrust/libproc_macro_internal"], [], ["grust_proc_macro_internal"], ["lib/libgrust_proc_macro_internal.a"],
                                     "Rust proc-macro internal support library (libgrust)"),
    "libgrust": ("data", ["libgrust"], [], [], [], "Rust runtime support build glue (libgrust)"),
    "libgcobol": ("lib", ["libgcobol", "libgcobol/compat", "libgcobol/posix"], ["include"], ["gcobol"], ["lib/libgcobol.so"],
                  "COBOL runtime library (libgcobol)"),
    "libgm2-pim": ("lib", ["libgm2/libm2pim"], ["include"], ["m2pim"], ["lib/libm2pim.a"],
                   "Modula-2 PIM runtime library (libgm2)"),
    "libgm2-iso": ("lib", ["libgm2/libm2iso"], ["include"], ["m2iso"], ["lib/libm2iso.a"],
                   "Modula-2 ISO runtime library (libgm2)"),
    "libgm2-cor": ("lib", ["libgm2/libm2cor"], ["include"], ["m2cor"], ["lib/libm2cor.a"],
                   "Modula-2 coroutines runtime library (libgm2)"),
    "libgm2-log": ("lib", ["libgm2/libm2log"], ["include"], ["m2log"], ["lib/libm2log.a"],
                   "Modula-2 logging runtime library (libgm2)"),
    "libgm2-min": ("lib", ["libgm2/libm2min"], ["include"], ["m2min"], ["lib/libm2min.a"],
                   "Modula-2 minimal runtime library (libgm2)"),
    "libgm2": ("data", ["libgm2"], [], [], [], "Modula-2 runtime build glue (libgm2)"),
    "libga68": ("lib", ["libga68"], ["include"], ["ga68"], ["lib/libga68.a"],
                "Algol 68 runtime library (libga68)"),
    "libada": ("data", ["libada"], [], [], [], "Ada runtime build glue (libada)"),
    "gnattools": ("data", ["gnattools"], [], [], [], "GNAT Ada tools build glue (gnattools)"),
    "gotools": ("data", ["gotools"], [], [], [], "gccgo tools build glue & man pages (gotools)"),
    "libsanitizer-backtrace": ("lib", ["libsanitizer/libbacktrace"], [], ["sanitizer_backtrace"], ["lib/libsanitizer_backtrace.a"],
                               "sanitizer private backtrace library (libsanitizer)"),
    "gcc-ginclude": ("data", ["gcc/ginclude"], ["include"], [], [],
                     "GCC fixed-inclusion headers (stddef.h, stdarg.h, stdbool.h)"),
    "gcc-doc": ("data", ["gcc/doc", "gcc/topics"], [], [], [],
                "GCC texinfo documentation sources (gcc/topics included)"),
    "gcc-po": ("data", ["gcc/po"], [], [], [], "GCC message translation catalogs"),
}

BUILD_INFRA_FILES = [
    "configure", "configure.ac", "Makefile.def", "Makefile.in", "Makefile.tpl",
    "ar-lib", "compile", "config-ml.in", "config.guess", "config.rpath", "config.sub",
    "depcomp", "install-sh", "libtool.m4", "libtool-ldflags", "ltgcc.m4", "ltmain.sh",
    "ltoptions.m4", "ltsugar.m4", "ltversion.m4", "lt~obsolete.m4", "missing",
    "mkdep", "mkinstalldirs", "move-if-change", "multilib.am", "symlink-tree",
    "test-driver", "ylwrap",
]
DIST_META_FILES = [
    "COPYING", "COPYING.LIB", "COPYING.RUNTIME", "COPYING3", "COPYING3.LIB",
    "ChangeLog", "ChangeLog.jit", "ChangeLog.tree-ssa", "README", "MAINTAINERS",
    "SECURITY.txt", "ABOUT-NLS", ".b4-config", ".dir-locals.el", ".editorconfig",
    ".gitattributes", ".gitignore", ".github", ".forgejo", "INSTALL",
]

# machine-description OS groups: atom -> filename prefixes under gcc/config/
OS_GROUPS = {
    "gcc-config-darwin": ["darwin", "host-darwin", "t-darwin", "x-darwin"],
    "gcc-config-freebsd": ["freebsd", "kfreebsd", "host-freebsd", "t-freebsd", "x-freebsd"],
    "gcc-config-netbsd": ["netbsd", "host-netbsd", "t-netbsd", "x-netbsd"],
    "gcc-config-openbsd": ["openbsd", "host-openbsd", "t-openbsd", "x-openbsd"],
    "gcc-config-dragonfly": ["dragonfly", "t-dragonfly"],
    "gcc-config-linux": ["linux", "glibc", "musl", "uclibc", "host-linux", "t-glibc", "t-linux", "t-musl", "t-uclibc", "x-linux"],
    "gcc-config-gnu": ["gnu-user", "gnu.h", "gnu-d.cc"],
    "gcc-config-solaris": ["sol2", "kopensolaris", "host-solaris", "t-sol2", "x-solaris"],
    "gcc-config-hpux": ["hpux", "host-hpux", "x-hpux"],
    "gcc-config-winnt": ["winnt", "t-winnt"],
    "gcc-config-lynx": ["lynx", "t-lynx"],
    "gcc-config-rtems": ["rtems", "t-rtems"],
    "gcc-config-fuchsia": ["fuchsia", "t-fuchsia"],
    "gcc-config-newlib": ["newlib", "picolibc"],
    "gcc-config-vxworks": ["vxworks", "vx-common", "t-vxworks"],
}
DIR_ATOMS = {"vxworks": "gcc-config-vxworks", "vms": "gcc-config-vms", "mingw": "gcc-config-mingw"}
COMMON_FILES = {"README", "default-c.cc", "default-d.cc", "default-jit.cc", "default-rust.cc",
                "elfos.h", "flat.h", "fused-madd.opt", "fused-madd.opt.urls", "g.opt", "g.opt.urls",
                "initfini-array.h", "rpath.opt", "rpath.opt.urls", "t-pnt16-warn", "t-sysroot-suffix",
                "print-sysroot-suffix.sh", "tm-dwarf2.h", "x-cflags-O1", "t-slibgcc"}

NON_ATOMIZED = {
    "gcc/testsuite": "compiler test-suite (verification support, not required build/use lines)",
    "libgo/testsuite": "Go runtime test-suite",
    "libphobos/testsuite": "D runtime test-suite",
    "contrib": "GCC developer-support tooling (style checkers, result comparison, release scripts)",
    "maintainer-scripts": "GCC release/maintainer workflow scripts",
}

FEATURES = """\
schema: 2
port: ports/gcc--gnu/{name}
version: "16.2.0"
version_range: "10.0.0..19.99.99"
license: "GPL-3.0-or-later WITH GCC-exception-3.1"
description: "GNU GCC 16.2.0 functional atom: {desc}"
abi_surface: {abi}
compat_ring: 0
exports_link_artifacts: {exports}
default_mode: source
modes:
  source:
    scope: store
    portable: true
    mutates_host: false
    source:
      url: "{url}"
      sha256: "{sha}"
    build_dependencies:
      - "plugins/systems/cc[bootstrap]"
      - "plugins/acquire/http-tar"
    consume_dependencies:{consume}
    runtime_dependencies: []
features: {{}}
"""

BUILD_LUA = 'return load_local("../_common.lua").component()\n'

USE_LUA = """\
-- Active dual-contract use.lua for library/header atom (§9.2: zero dev-var leak in activate).
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        local isWin = (util.path_sep() == ";") or (ctx and ctx.target_facts and ctx.target_facts.os == "windows")
        local incVar = isWin and "INCLUDE" or "CPATH"
        local libVar = isWin and "LIB" or "LIBRARY_PATH"
        util.prepend(env, incVar, m.includes)
        util.prepend(env, libVar, m.libdirs)
        if m.prefix and m.prefix ~= "" and not isWin then
            util.prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
        end
        return {
            includes = m.includes or {},
            libdirs = m.libdirs or {},
            runtime_libdirs = m.runtime_libdirs or {},
            libs = m.libs or {},
        }
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        local isWin = (util.path_sep() == ";") or (ctx and ctx.target_facts and ctx.target_facts.os == "windows")
        local rdirs = m.runtime_libdirs or ((m.linkage == "shared" or m.scope == "system") and m.libdirs or {})
        local ldKey = isWin and "PATH" or ((ctx and ctx.target_facts and ctx.target_facts.os == "macos") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH")
        util.prepend(env, ldKey, rdirs)
    end,
}
"""


def comp_entry(kind, paths, inc, libs, vfiles):
    return {
        "kind": kind,
        "subdir": paths[0],
        "extract_paths": paths,
        "binaries": [],
        "include_subdirs": inc,
        "lib_subdirs": ["lib"] if kind == "lib" else [],
        "libs": libs,
        "virtual_files": vfiles,
    }


def main():
    import yaml
    facts_path = os.path.join(FAMILY, "facts.yaml")
    facts = yaml.safe_load(open(facts_path))
    comps = facts.setdefault("components", {})
    added = 0

    def add(name, entry):
        nonlocal added
        if name in comps:
            return
        comps[name] = entry
        added += 1

    for name, (kind, paths, inc, libs, vfiles, desc) in NEW_COMPONENTS.items():
        add(name, comp_entry(kind, paths, inc, libs, vfiles))
    add("dist-build-infra", comp_entry("data", ["config"] + BUILD_INFRA_FILES, [], [], []))
    add("dist-meta", comp_entry("data", DIST_META_FILES, [], [], []))

    owned_paths = set()
    for c in comps.values():
        owned_paths.update(c.get("extract_paths", []))
    for d in sorted(os.listdir(CONF)):
        p = os.path.join(CONF, d)
        rel = "gcc/config/" + d
        if not os.path.isdir(p) or d in DIR_ATOMS or rel in owned_paths:
            continue
        add("gcc-config-" + d, comp_entry("data", [rel], [], [], []))
    for d, atom in DIR_ATOMS.items():
        add(atom, comp_entry("data", ["gcc/config/" + d], [], [], []))

    top_files = sorted(f for f in os.listdir(CONF) if os.path.isfile(os.path.join(CONF, f)))
    taken = set()
    for name, prefixes in OS_GROUPS.items():
        paths = []
        for f in top_files:
            if any(f == pfx or f.startswith(pfx) for pfx in prefixes):
                paths.append("gcc/config/" + f)
                taken.add(f)
        if name == "gcc-config-vxworks":
            paths.append("gcc/config/vxworks")
        if paths:
            add(name, comp_entry("data", sorted(paths), [], [], []))
    common_paths = sorted("gcc/config/" + f for f in top_files if f in COMMON_FILES and f not in taken)
    add("gcc-config-common", comp_entry("data", common_paths, [], [], []))

    diag = comps.get("gcc-diagnostics")
    if diag and "gcc/custom-sarif-properties" not in diag.get("extract_paths", []):
        diag["extract_paths"] = list(diag.get("extract_paths", [])) + ["gcc/custom-sarif-properties"]
    sc = comps.get("sanitizer-common")
    if sc and "libsanitizer/include" not in sc.get("extract_paths", []):
        sc["extract_paths"] = list(sc.get("extract_paths", [])) + ["libsanitizer/include"]

    facts["non_atomized"] = NON_ATOMIZED
    with open(facts_path, "w") as fh:
        yaml.safe_dump(facts, fh, sort_keys=False, allow_unicode=True, width=200)
    print(f"facts.yaml: +{added} components, {len(comps)} total")

    # atom dirs for every NEW component + machine-description atoms
    def write_atom(name, desc, abi, exports, consume_ports):
        d = os.path.join(FAMILY, name)
        os.makedirs(d, exist_ok=True)
        consume = "".join('\n      - "%s"' % cp for cp in consume_ports) or " []"
        open(os.path.join(d, "features.yaml"), "w").write(FEATURES.format(
            name=name, desc=desc, abi=abi, exports="true" if exports else "false",
            url=SRC_URL, sha=SRC_SHA, consume=consume))
        open(os.path.join(d, "build.lua"), "w").write(BUILD_LUA)
        open(os.path.join(d, "use.lua"), "w").write(USE_LUA)

    n = 0
    for name, (kind, paths, inc, libs, vfiles, desc) in NEW_COMPONENTS.items():
        write_atom(name, desc, "c" if kind == "lib" else "tool", kind == "lib",
                   ["ports/gcc--gnu/config"] if inc else [])
        n += 1
    write_atom("dist-build-infra", "Top-level autotools build infrastructure (configure, Makefile machinery, config/ m4 macros)",
               "tool", False, [])
    write_atom("dist-meta", "Distribution license, readme & repository meta files", "tool", False, [])
    n += 2
    for name in comps:
        if not name.startswith("gcc-config-"):
            continue
        target = name[len("gcc-config-"):]
        desc = ("GCC shared machine-description support files (elfos, default-*.cc, fused-madd, t-slibgcc)"
                if name == "gcc-config-common" else
                "GCC machine description & platform support files for " + target)
        write_atom(name, desc, "tool", False, [])
        n += 1
    print(f"atom dirs written: {n}")


if __name__ == "__main__":
    main()
