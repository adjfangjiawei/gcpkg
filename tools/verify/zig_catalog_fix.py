#!/usr/bin/env python3
"""zig_catalog_fix.py — close the zig--ziglang distribution coverage gap.

Audit found 215 wheel-payload files owned by no atom (lib/compiler/** tool
sources, 44 std singletons, docs, lldb, LICENSE/README). This script:
  1. adds 28 component entries to facts.yaml
  2. creates the 28 atom dirs (features.yaml + build.lua + use.lua)
  3. regroups family features.yaml (full-std += std atoms, new compiler-src /
     autodoc / dist-meta features)

Run from the repo root. Idempotent (regenerates atom dirs in place).
"""
import os
import re

FAMILY = "ports/zig--ziglang"

NEW_COMPONENTS = {
    # lib/compiler tool-source units
    "compiler-maker": ["lib/compiler/Maker.zig", "lib/compiler/Maker"],
    "compiler-aro": ["lib/compiler/aro"],
    "compiler-reduce": ["lib/compiler/reduce.zig", "lib/compiler/reduce"],
    "compiler-resinator": ["lib/compiler/resinator"],
    "compiler-translate-c": ["lib/compiler/translate-c"],
    "compiler-objcopy": ["lib/compiler/objcopy.zig"],
    "compiler-objdump": ["lib/compiler/objdump.zig"],
    "compiler-configurer": ["lib/compiler/configurer.zig"],
    "compiler-test-runner": ["lib/compiler/test_runner.zig"],
    "compiler-std-docs": ["lib/compiler/std-docs.zig"],
    "compiler-util": ["lib/compiler/util.zig"],
    # std singletons grouped by cohesive functional unit
    "std-c": ["lib/std/c.zig", "lib/std/c"],
    "std-object-formats": ["lib/std/elf.zig", "lib/std/coff.zig", "lib/std/macho.zig",
                           "lib/std/pdb.zig", "lib/std/pie.zig", "lib/std/spirv.zig", "lib/std/wasm.zig"],
    "std-containers": ["lib/std/BitStack.zig", "lib/std/DoublyLinkedList.zig", "lib/std/SinglyLinkedList.zig",
                       "lib/std/deque.zig", "lib/std/hash_map.zig", "lib/std/multi_array_list.zig",
                       "lib/std/priority_dequeue.zig", "lib/std/priority_queue.zig", "lib/std/treap.zig",
                       "lib/std/static_string_map.zig", "lib/std/buf_map.zig", "lib/std/buf_set.zig"],
    "std-thread": ["lib/std/Thread.zig"],
    "std-start": ["lib/std/start.zig"],
    "std-valgrind": ["lib/std/valgrind.zig", "lib/std/valgrind"],
    "std-dynamic-library": ["lib/std/dynamic_library.zig"],
    "std-simd": ["lib/std/simd.zig"],
    "std-uri": ["lib/std/Uri.zig"],
    "std-log": ["lib/std/log.zig"],
    "std-leb128": ["lib/std/leb128.zig"],
    "std-semver": ["lib/std/SemanticVersion.zig"],
    "std-progress": ["lib/std/Progress.zig"],
    "std-assembly": ["lib/std/lang.zig", "lib/std/lang"],
    # distribution extras
    "docs": ["lib/docs"],
    "lldb": ["lib/lldb"],
    "dist-meta": ["LICENSE", "README.md"],
}

DESCRIPTIONS = {
    "compiler-maker": "Zig compiler build-system-as-library (Maker steps, fetch, graph)",
    "compiler-aro": "aro C-compiler frontend library used by zig translate-c / cc1",
    "compiler-reduce": "zig reduce bug-reduction tool source",
    "compiler-resinator": "Windows .rc script compiler (resinator) source",
    "compiler-translate-c": "zig translate-c (C header translation) source",
    "compiler-objcopy": "zig objcopy tool source",
    "compiler-objdump": "zig objdump tool source",
    "compiler-configurer": "zig configurer tool source",
    "compiler-test-runner": "zig default test runner source",
    "compiler-std-docs": "zig std-docs (autodoc generator) source",
    "compiler-util": "zig compiler shared utility source",
    "std-c": "Zig std libc bindings (per-OS c.zig overlay)",
    "std-object-formats": "Zig std executable/object format parsers (ELF/COFF/MachO/PDB/PIE/SPIR-V/Wasm)",
    "std-containers": "Zig std generic containers (lists, hash maps, queues, treap, bit stack)",
    "std-thread": "Zig std threading (Thread, mutexes, wait groups)",
    "std-start": "Zig std process startup/entry (start.zig)",
    "std-valgrind": "Zig std Valgrind client requests (cachegrind/callgrind/memcheck)",
    "std-dynamic-library": "Zig std dynamic library loading (dlopen-style)",
    "std-simd": "Zig std SIMD helpers",
    "std-uri": "Zig std URI parsing & formatting",
    "std-log": "Zig std logging",
    "std-leb128": "Zig std LEB128 integer codec",
    "std-semver": "Zig std semantic-version parsing & comparison",
    "std-progress": "Zig std terminal progress reporting",
    "std-assembly": "Zig std inline-assembly support (lang/assembly)",
    "docs": "Zig autodoc web viewer assets (lib/docs)",
    "lldb": "LLDB pretty-printers for Zig types (lib/lldb)",
    "dist-meta": "Zig distribution license & readme (LICENSE, README.md)",
}

FEATURES_YAML = """\
schema: 2
port: ports/zig--ziglang/{name}
version: "0.17.1"
version_range: "0.13.0..0.99.99"
license: "MIT"
description: "Zig 0.17.1 functional atom: {desc}"
abi_surface: tool
compat_ring: 0
exports_link_artifacts: false
default_mode: binary
modes:
  binary:
    scope: store
    portable: true
    mutates_host: false
    build_dependencies:
      - "plugins/acquire/source-acquire"
      - "plugins/acquire/http-tar"
      - "plugins/acquire/7zip-archive"
    runtime_dependencies: []
features: {{}}
"""

BUILD_LUA = 'return load_local("../_common.lua").component()\n'

USE_LUA = """\
-- Active dual-contract use.lua for library/header/data atom (§9.2: zero dev-var leak in activate).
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


def yaml_escape_paths(paths):
    return "[" + ", ".join('"%s"' % p for p in paths) + "]"


def main():
    # 1. facts.yaml components
    facts_path = os.path.join(FAMILY, "facts.yaml")
    text = open(facts_path).read()
    block_lines = []
    for name, paths in NEW_COMPONENTS.items():
        block_lines.append('  %s: { kind: "data", extract_paths: %s }' % (name, yaml_escape_paths(paths)))
    block = "\n".join(block_lines)
    if "compiler-maker" in text:
        print("facts.yaml: components already extended, rewriting block")
        # drop old generated block lines
        lines = [l for l in text.splitlines() if not re.match(r"  (compiler-(maker|aro|reduce|resinator|translate-c|objcopy|objdump|configurer|test-runner|std-docs|util)|std-(c|object-formats|containers|thread|start|valgrind|dynamic-library|simd|uri|log|leb128|semver|progress|assembly)|docs|lldb|dist-meta): ", l)]
        text = "\n".join(lines) + "\n"
    # insert before 'source_cmake_isolation_flags' anchor? components block ends at EOF or next top key.
    # facts.yaml layout: keys ... binary_releases: ... components: {existing 51}. Append at end of components.
    # components entries are indented 2 spaces under 'components:'. Append after the LAST existing component line.
    m = re.search(r"(^components:\n(?:  .*\n|\n)*)", text, re.M)
    assert m, "components block not found"
    text = text[:m.end()] + block + "\n" + text[m.end():]
    open(facts_path, "w").write(text)
    print("facts.yaml: +%d components" % len(NEW_COMPONENTS))

    # 2. atom dirs
    for name in NEW_COMPONENTS:
        d = os.path.join(FAMILY, name)
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, "features.yaml"), "w").write(
            FEATURES_YAML.format(name=name, desc=DESCRIPTIONS[name]))
        open(os.path.join(d, "build.lua"), "w").write(BUILD_LUA)
        open(os.path.join(d, "use.lua"), "w").write(USE_LUA)
    print("atom dirs: %d regenerated" % len(NEW_COMPONENTS))

    # 3. family features.yaml regroup
    fam_path = os.path.join(FAMILY, "features.yaml")
    fam = open(fam_path).read()
    std_new = [n for n in NEW_COMPONENTS if n.startswith("std-")]
    # extend full-std list
    anchor = '      - "ports/zig--ziglang/std-zon"\n'
    assert anchor in fam
    add = "".join('      - "ports/zig--ziglang/%s"\n' % n for n in sorted(std_new))
    fam = fam.replace(anchor, anchor + add, 1)
    # new feature blocks after sanitizers block (append at end of features)
    extra = (
        '  compiler-src:\n'
        '    default: false\n'
        '    description: "Opt-in Zig compiler tool-source functional atoms (Maker/aro/translate-c/objcopy/objdump/reduce/resinator/test-runner; reference source shipped in lib/compiler)"\n'
        '    runtime_requires:\n'
        + "".join('      - "ports/zig--ziglang/%s"\n' % n for n in sorted(NEW_COMPONENTS) if n.startswith("compiler-"))
        + '  autodoc:\n'
        '    default: false\n'
        '    description: "Opt-in Zig autodoc web viewer (lib/docs) & LLDB pretty-printers (lib/lldb)"\n'
        '    runtime_requires:\n'
        '      - "ports/zig--ziglang/docs"\n'
        '      - "ports/zig--ziglang/lldb"\n'
        '  dist-meta:\n'
        '    default: false\n'
        '    description: "Zig distribution license & readme files"\n'
        '    runtime_requires:\n'
        '      - "ports/zig--ziglang/dist-meta"\n'
    )
    if "compiler-src:" not in fam:
        fam = fam.rstrip() + "\n" + extra
    open(fam_path, "w").write(fam)
    print("family features.yaml regrouped")


if __name__ == "__main__":
    main()
