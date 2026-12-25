#!/usr/bin/env python3
"""gen_libbacktrace_port.py — generate ports/libbacktrace--ianlancetaylor/*.

One-time family generator + coverage audit for the libbacktrace atomization
(ATOMIC_GRANULARITY.md: one functional point per atom). Atom boundaries come
from each upstream TU's own header comment (state lifecycle, allocation with/
without mmap = one config-variant atom, file views with/without mmap = ditto,
DWARF reading, ELF/Mach-O/PE-COFF/XCOFF symbolization, ...).

Source pin: ianlancetaylor/libbacktrace commit 0b9b49cf4a2c9229fc052d6716e1528b2f23e91a
(codeload tarball sha256 fabcb6868b3d09734d4c537637dacac0bf8c9aa28e07486de5c6ce2eb749d413).

Usage:
  python3 tools/verify/gen_libbacktrace_port.py            # emit the family
  python3 tools/verify/gen_libbacktrace_port.py --audit    # coverage conservation
"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FAM = os.path.join(ROOT, "ports", "libbacktrace--ianlancetaylor")

PIN_URL = "https://codeload.github.com/ianlancetaylor/libbacktrace/tar.gz/0b9b49cf4a2c9229fc052d6716e1528b2f23e91a"
PIN_SHA = "fabcb6868b3d09734d4c537637dacac0bf8c9aa28e07486de5c6ce2eb749d413"
VERSION = "1.0.0"
V_RANGE = "0.0.0..99.99.99"
LICENSE = "BSD-3-Clause"

# atom -> dict(files=[...] or sources=[...], desc=..., deps=[...], defines=[...])
# dwarf.c/elf.c clusters come from tools/verify/gen_libbacktrace_split.py (§7.0.4
# anchored patches + cross-atom export contract); each cluster atom compiles the
# same patched copy with its own LBT_<FILE>_<CLUSTER> define. Alternative
# implementations of one functional unit (alloc, views, unwinder, object format)
# are separate atoms; `ALTERNATIVES` marks the groups and the default member.
ATOMS = {
    "headers": dict(
        files=["backtrace.h", "internal.h", "filenames.h", "backtrace-supported.h.in"],
        desc="libbacktrace public & internal headers (L0 config/header layer)",
        deps=[]),
    "state": dict(
        files=["state.c"],
        desc="backtrace_state lifecycle (create/lookup of per-object state)",
        deps=["headers"]),
    "atomic": dict(
        files=["atomic.c"],
        desc="atomic operation fallbacks for hosts without builtins",
        deps=["headers"]),
    "alloc": dict(
        files=["alloc.c"],
        desc="state memory allocation (malloc-based variant, upstream alloc.c \"without mmap\")",
        deps=["headers", "state"]),
    "alloc-mmap": dict(
        files=["mmap.c"],
        desc="state memory allocation (mmap-based variant, upstream mmap.c)",
        deps=["headers", "state"]),
    "alloc-instrumented": dict(
        files=["instrumented_alloc.c"],
        desc="state memory allocation (instrumented variant: wraps alloc.c with malloc/realloc redefinition)",
        deps=["headers", "state"]),
    "view": dict(
        files=["read.c"],
        desc="file byte-range views (read()-based variant, upstream read.c \"without mmap\")",
        deps=["headers", "state", "alloc"]),
    "view-mmapio": dict(
        files=["mmapio.c"],
        desc="file byte-range views (mmap-based variant, upstream mmapio.c)",
        deps=["headers", "state", "alloc"]),
    "posix-io": dict(
        files=["posix.c"],
        desc="POSIX file open/close descriptor I/O routines",
        deps=["headers", "state", "alloc"]),
    "sort": dict(
        files=["sort.c"],
        desc="allocation-free stable-ish sort used by DWARF indexing",
        deps=["headers"]),
    "simple": dict(
        files=["simple.c"],
        desc="backtrace_simple: unwind-less stack walk via frame pointers",
        deps=["headers", "state", "atomic", "alloc"]),
    "print": dict(
        files=["print.c"],
        desc="print the current backtrace (PC->symbol formatting)",
        deps=["headers", "state", "fileline"]),
    "fileline": dict(
        files=["fileline.c"],
        desc="file/line lookup API dispatch over the symbolization backends",
        deps=["headers", "state"]),
    "dwarf-buf": dict(
        sources=[{"src": "dwarf.c", "patch": "patches/dwarf.yaml"}],
        defines=["LBT_DWARF_DWARF_BUF"],
        desc="DWARF buffer primitives (dwarf_buf cursor: bounds-checked reads & LEB128)",
        deps=["headers", "state", "alloc", "atomic"]),
    "dwarf-attr": dict(
        sources=[{"src": "dwarf.c", "patch": "patches/dwarf.yaml"}],
        defines=["LBT_DWARF_DWARF_ATTR"],
        desc="DWARF attribute decoding (abbrev application, string/index resolution)",
        deps=["headers", "state", "alloc", "atomic", "dwarf-buf"]),
    "dwarf-abbrev": dict(
        sources=[{"src": "dwarf.c", "patch": "patches/dwarf.yaml"}],
        defines=["LBT_DWARF_DWARF_ABBREV"],
        desc="DWARF abbreviation-table parsing & per-unit abbrev cache",
        deps=["headers", "state", "alloc", "atomic", "dwarf-buf", "dwarf-attr"]),
    "dwarf-index": dict(
        sources=[{"src": "dwarf.c", "patch": "patches/dwarf.yaml"}],
        defines=["LBT_DWARF_DWARF_INDEX"],
        desc="DWARF unit/function address index (binary-search maps & overlap resolution)",
        deps=["headers", "state", "alloc", "atomic", "sort", "dwarf-buf"]),
    "dwarf-lines": dict(
        sources=[{"src": "dwarf.c", "patch": "patches/dwarf.yaml"}],
        defines=["LBT_DWARF_DWARF_LINES"],
        desc="DWARF line-table program reading & PC->line search",
        deps=["headers", "state", "alloc", "atomic", "dwarf-buf", "dwarf-attr"]),
    "dwarf-ranges": dict(
        sources=[{"src": "dwarf.c", "patch": "patches/dwarf.yaml"}],
        defines=["LBT_DWARF_DWARF_RANGES"],
        desc="DWARF ranges/pcrange resolution & unit address-map building",
        deps=["headers", "state", "alloc", "atomic", "sort", "dwarf-buf", "dwarf-attr",
              "dwarf-abbrev", "dwarf-index"]),
    "dwarf-function": dict(
        sources=[{"src": "dwarf.c", "patch": "patches/dwarf.yaml"}],
        defines=["LBT_DWARF_DWARF_FUNCTION"],
        desc="DWARF function-info tables (subprogram names, inline ranges)",
        deps=["headers", "state", "alloc", "atomic", "sort", "dwarf-buf", "dwarf-attr",
              "dwarf-abbrev", "dwarf-index", "dwarf-ranges", "dwarf-lookup"]),
    "dwarf-lookup": dict(
        sources=[{"src": "dwarf.c", "patch": "patches/dwarf.yaml"}],
        defines=["LBT_DWARF_DWARF_LOOKUP"],
        desc="DWARF PC lookup & backtrace_dwarf_add entry point (unit selection, callback glue)",
        deps=["headers", "state", "alloc", "atomic", "sort", "dwarf-buf", "dwarf-index",
              "dwarf-lines", "dwarf-ranges", "dwarf-function"]),
    "elf-io": dict(
        sources=[{"src": "elf.c", "patch": "patches/elf.yaml"}],
        defines=["LBT_ELF_ELF_IO"],
        desc="ELF byte-view acquisition helpers (elf_get_view/elf_release_view)",
        deps=["headers", "state", "alloc", "view"]),
    "elf-crc": dict(
        sources=[{"src": "elf.c", "patch": "patches/elf.yaml"}],
        defines=["LBT_ELF_ELF_CRC"],
        desc="ELF CRC-32 (in-memory and streaming file variant)",
        deps=["headers", "state", "alloc"]),
    "elf-syms": dict(
        sources=[{"src": "elf.c", "patch": "patches/elf.yaml"}],
        defines=["LBT_ELF_ELF_SYMS"],
        desc="ELF symtab/dynsym reading & syminfo data assembly",
        deps=["headers", "state", "alloc", "atomic", "view", "elf-io"]),
    "elf-debuglink": dict(
        sources=[{"src": "elf.c", "patch": "patches/elf.yaml"}],
        defines=["LBT_ELF_ELF_DEBUGLINK"],
        desc="ELF separate-debug-file discovery (.gnu_debuglink/.note.gnu.build-id paths)",
        deps=["headers", "state", "alloc", "posix-io", "elf-crc"]),
    "elf-zlib": dict(
        sources=[{"src": "elf.c", "patch": "patches/elf.yaml"}],
        defines=["LBT_ELF_ELF_ZLIB"],
        desc="ELF zlib inflate core (fixed/dynamic Huffman tables, checksum verify)",
        deps=["headers", "state", "alloc"]),
    "elf-zstd": dict(
        sources=[{"src": "elf.c", "patch": "patches/elf.yaml"}],
        defines=["LBT_ELF_ELF_ZSTD"],
        desc="ELF zstd decompression core (FSE/Huffman entropy tables & frame decode)",
        deps=["headers", "state", "alloc", "elf-zlib"]),
    "elf-lzma": dict(
        sources=[{"src": "elf.c", "patch": "patches/elf.yaml"}],
        defines=["LBT_ELF_ELF_LZMA"],
        desc="ELF LZMA decompression (range decoder, match/literal decoding)",
        deps=["headers", "state", "alloc", "elf-crc", "elf-zlib"]),
    "elf-uncompress": dict(
        sources=[{"src": "elf.c", "patch": "patches/elf.yaml"}],
        defines=["LBT_ELF_ELF_UNCOMPRESS"],
        desc="ELF compressed-section dispatch (zdebug/chdr front ends over zlib/zstd/lzma)",
        deps=["headers", "state", "alloc", "elf-zlib", "elf-zstd"]),
    "elf-file": dict(
        sources=[{"src": "elf.c", "patch": "patches/elf.yaml"}],
        defines=["LBT_ELF_ELF_FILE"],
        desc="ELF object entry (elf_add, phdr callback, backtrace_initialize)",
        deps=["headers", "state", "alloc", "atomic", "view", "posix-io", "fileline",
              "dwarf-lookup", "elf-io", "elf-syms", "elf-debuglink", "elf-uncompress",
              "elf-lzma"]),
    "macho": dict(
        files=["macho.c"],
        desc="Mach-O object symbolization backend",
        deps=["headers", "state", "alloc", "dwarf-lookup"]),
    "pecoff": dict(
        files=["pecoff.c"],
        desc="PE/COFF object symbolization backend",
        deps=["headers", "state", "alloc", "dwarf-lookup"]),
    "xcoff": dict(
        files=["xcoff.c"],
        desc="XCOFF object symbolization backend",
        deps=["headers", "state", "alloc", "dwarf-lookup"]),
    "unknown": dict(
        files=["unknown.c"],
        desc="unknown-object-format fallback symbolizer",
        deps=["headers", "state"]),
    "nounwind": dict(
        files=["nounwind.c"],
        desc="no-unwinder entry points for builds without unwind support",
        deps=["headers"]),
    "backtrace-core": dict(
        files=["backtrace.c"],
        desc="core library entry points and callback dispatch",
        deps=["headers", "state", "alloc", "atomic"]),
}

# groups of atoms implementing one functional unit in mutually exclusive variants;
# the first member is the default the assembled lib links.
ALTERNATIVES = {
    "alloc": ["alloc", "alloc-mmap", "alloc-instrumented"],
    "view": ["view", "view-mmapio"],
    "unwind": ["backtrace-core", "nounwind"],
    "object-format": ["elf-file", "macho", "pecoff", "xcoff", "unknown"],
}

NON_ATOMIZED = [
    "configure.ac", "configure", "Makefile.am", "Makefile.in", "aclocal.m4",
    "config.guess", "config.sub", "compile", "config", "install-sh",
    "backtrace-supported.h.in generation tooling (filetype.awk)",
    "test suite (btest.c edtest*.c mdtest.c mtest.c stest.c ttest.c unittest.c "
    "testlib.* test_format.c strippedtest.c allocfail.* xztest.c zstdtest.c ztest.c)",
    "auxiliary scripts (install-debuginfo-for-buildid.sh.in)",
]

LIB_ASSEMBLED = "libbacktrace"

FEATURES_LEAF = """\
schema: 2
port: ports/libbacktrace--ianlancetaylor/{name}
version: "{version}"
version_range: "{vrange}"
license: "{license}"
homepage: "https://github.com/ianlancetaylor/libbacktrace"
description: "libbacktrace functional atom: {desc}"
url_template: "https://codeload.github.com/ianlancetaylor/libbacktrace/tar.gz/{{version}}"
abi_surface: c
compat_ring: 2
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
      strip: 1
      extract_paths:
{extracts}
    build_dependencies:
      - "plugins/acquire/http-tar"
      - "plugins/toolchain/c-toolchain"
      - "plugins/systems/cc"
      - "plugins/recipe"
    consume_dependencies:{consume}
    runtime_dependencies: []
features: {{}}
"""

BUILD_LEAF = """\
local common = load_local("../_common.lua")
return common.atom()
"""

BUILD_HEADERS = """\
local common = load_local("../_common.lua")
return common.headers()
"""

BUILD_LIB = """\
local common = load_local("../_common.lua")
return common.libbacktrace()
"""

USE_LEAF = """\
-- Active dual-contract use.lua (consume=dev/build, activate=runtime only; ZERO static values!)
local util = require("gcpkg.util")
local function add_runtime_loader(ctx, env, m)
    if m.linkage == "shared" or m.scope == "system" then
        local sep = util.path_sep()
        if sep == ";" then
            util.prepend(env, "PATH", util.join(m.prefix, "bin"))
            util.prepend(env, "PATH", m.libdirs)
        else
            local tgtOs = (ctx and ctx.target_facts and ctx.target_facts.os)
                or (ctx and ctx.host_facts and ctx.host_facts.os) or ""
            local key = (tgtOs == "macos" or tgtOs == "darwin") and "DYLD_LIBRARY_PATH" or "LD_LIBRARY_PATH"
            util.prepend(env, key, m.libdirs)
        end
    end
end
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
        add_runtime_loader(ctx, env, m)
    end,
}
"""

COMMON_LUA = """\
-- Pure behavior-only atomic build factory for ports/libbacktrace--ianlancetaylor/*
-- (ZERO static values in Lua! Data: platform_macros.yaml).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function load_macros(ctx)
    local pdir = ctx.port_dir or "."
    local fdir = (ctx.fs and ctx.fs.isfile(util.join(pdir, "platform_macros.yaml"))) and pdir
        or ((ctx.family_dir and ctx.fs and ctx.fs.isfile(util.join(ctx.family_dir, "platform_macros.yaml"))) and ctx.family_dir)
        or util.dirname(pdir)
    local full = util.join(fdir, "platform_macros.yaml")
    local txt = ctx.fs and ctx.fs.read(full) or nil
    if not txt then error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(full)) end
    return yaml.parse(txt) or {}
end

local function atomic_of(ctx, macros)
    return ctx.use((macros.deps or {}).recipe).atomic
end

local function resolve_atom_spec(ctx)
    local macros = load_macros(ctx)
    local leaf = tostring(ctx.port_id or ctx.name or ""):match("([^/]+)$")
    local spec = leaf and macros.atoms and macros.atoms[leaf] or nil
    if type(spec) ~= "table" then
        error("E_PORT_MISSING_DATA_YAML: atom '" .. tostring(leaf) .. "' missing from platform_macros.yaml")
    end
    return macros, leaf, spec
end

function M.headers()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            local src = macros.source or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256 }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            local atomic = atomic_of(ctx, macros)
            atomic.check_version_range(ctx.name, tostring(ctx.version or macros.version), macros.version_min, macros.version_max)
            return atomic.build_headers(ctx, macros)
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            return atomic_of(ctx, macros).formal_headers(ctx, macros)
        end,
    }
end

function M.atom()
    return {
        resolve_inputs = function(ctx)
            local macros, atomName, spec = resolve_atom_spec(ctx)
            local src = macros.source or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256, atom = atomName, defines = spec.defines, digests = atomic_of(ctx, macros).patch_digests(ctx, spec.sources) }
        end,
        build = function(ctx)
            local macros, atomName, spec = resolve_atom_spec(ctx)
            return atomic_of(ctx, macros).build_atom(ctx, macros, atomName, spec)
        end,
        formal_install = function(ctx)
            local macros, atomName, spec = resolve_atom_spec(ctx)
            return atomic_of(ctx, macros).formal_atom(ctx, macros, atomName, spec)
        end,
    }
end

function M.libbacktrace()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            return { mode = ctx.mode or "source", version = ctx.version or macros.version }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            return atomic_of(ctx, macros).build_assembled_lib(ctx, macros, "libbacktrace")
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            return atomic_of(ctx, macros).formal_assembled_lib(ctx, macros, "libbacktrace")
        end,
    }
end

return M
"""


def atom_specs_yaml() -> str:
    out = ["atoms:"]
    for name, a in ATOMS.items():
        if name == "headers":
            continue
        out.append(f"  {name}:")
        out.append(f"    lib_name: \"backtrace_{name.replace('-', '_')}\"")
        out.append(f"    cmake_package: \"backtrace_{name.replace('-', '_')}\"")
        out.append(f"    cmake_target: \"Backtrace::{name.replace('-', '_')}\"")
        out.append(f"    pc_name: \"libbacktrace-{name}\"")
        out.append(f"    pc_description: \"Atomic libbacktrace unit: {a['desc']}\"")
        if "sources" in a:
            parts = []
            for e in a["sources"]:
                if isinstance(e, dict):
                    parts.append("{src: %s, patch: %s}" % (json_str(e["src"]), json_str(e["patch"])))
                else:
                    parts.append(json_str(e))
            out.append("    sources: [%s]" % ", ".join(parts))
        else:
            srcs = ", ".join(f'"{f}"' for f in a["files"])
            out.append(f"    sources: [{srcs}]")
        if a.get("defines"):
            out.append("    defines: [%s]" % ", ".join(json_str(d) for d in a["defines"]))
        out.append('    include_subdirs: ["."]')
        if a["deps"]:
            out.append("    atom_deps:")
            for d in a["deps"]:
                if d == "headers":
                    out.append('      - { id: "ports/libbacktrace--ianlancetaylor/headers", include_first: true }')
                else:
                    dn = d.replace("-", "_")
                    out.append(f'      - {{ id: "ports/libbacktrace--ianlancetaylor/{d}", lib: "backtrace_{dn}", cmake_package: "backtrace_{dn}", cmake_target: "Backtrace::{dn}", pc_name: "libbacktrace-{d}" }}')
        else:
            out.append("    atom_deps: []")
    return "\n".join(out)


def platform_macros_yaml() -> str:
    return f"""\
# Static platform facts & atomic specs for ports/libbacktrace--ianlancetaylor
# (pinned snapshot {PIN_URL.rsplit('/', 1)[-1]}). ZERO static values in Lua!
schema: 1
family: ports/libbacktrace--ianlancetaylor
version: "{VERSION}"
version_min: "0.0.0"
version_max: "99.99.99"
license: "{LICENSE}"
homepage: "https://github.com/ianlancetaylor/libbacktrace"
languages: "C"

source:
  url: "{PIN_URL}"
  sha256: "{PIN_SHA}"
  strip: 1

deps:
  recipe: "plugins/recipe"
  c_toolchain: "plugins/toolchain/c-toolchain"
  cc: "plugins/systems/cc"
  http_tar: "plugins/acquire/http-tar"
  headers: "ports/libbacktrace--ianlancetaylor/headers"

headers:
  files:
    - {{ src: "backtrace.h", dst: "backtrace.h" }}
    - {{ src: "internal.h", dst: "internal.h" }}
    - {{ src: "filenames.h", dst: "filenames.h" }}
  license_src: "LICENSE"
  license_dst: "share/licenses/libbacktrace/LICENSE"
  formal_stub: "/* formal libbacktrace header */\\n"

cflags:
  posix: ["-fvisibility=hidden"]

config_h:
  filename: "config.h"
  guard: "GCPKG_LIBBACKTRACE_CONFIG_H"
  macros:
    BACKTRACE_ELF_SIZE: 64
    BACKTRACE_XCOFF_SIZE: 32
    HAVE_ATOMIC_FUNCTIONS: 1
    HAVE_SYNC_FUNCTIONS: 1
    HAVE_CLOCK_GETTIME: 1
    HAVE_DECL_GETPAGESIZE: 1
    HAVE_DECL_STRNLEN: 1
    HAVE_DLFCN_H: 1
    HAVE_DL_ITERATE_PHDR: 1
    HAVE_FCNTL: 1
    HAVE_INTTYPES_H: 1
    HAVE_LINK_H: 1
    HAVE_LSTAT: 1
    HAVE_MEMORY_H: 1
    HAVE_READLINK: 1
    HAVE_STDINT_H: 1
    HAVE_STDLIB_H: 1
    HAVE_STRINGS_H: 1
    HAVE_STRING_H: 1
    HAVE_SYS_MMAN_H: 1
    HAVE_SYS_STAT_H: 1
    HAVE_SYS_TYPES_H: 1
    HAVE_UNISTD_H: 1
    STDC_HEADERS: 1
    SIZEOF_VOID_P: 8
    _GNU_SOURCE: 1

artifacts:
  static_lib_ext_by_os:
    windows: ".lib"
    default: ".a"
  static_lib_prefix_by_os:
    windows: ""
    default: "lib"

{atom_specs_yaml()}

libbacktrace:
  lib_name: "backtrace"
  cmake_package: "Backtrace"
  cmake_target: "Backtrace::Backtrace"
  pc_name: "libbacktrace"
  pc_description: "GNU libbacktrace (thin-assembled from its functional atoms)"
  alternatives:
{chr(10).join(f"  {g}: [{', '.join(members)}]" for g, members in ALTERNATIVES.items())}
base_atoms:
{chr(10).join(f'    - {{ id: "ports/libbacktrace--ianlancetaylor/{n}", lib: "backtrace_{n.replace("-", "_")}" }}' for n in ATOMS if n != "headers" and not any(n in g and n != g[0] for g in ALTERNATIVES.values()))}

umbrella:
  members:
{chr(10).join(f'    - {{ id: "ports/libbacktrace--ianlancetaylor/{n}" }}' for n in ATOMS)}

non_atomized:
{chr(10).join(f"  - {json_str(t)}" for t in NON_ATOMIZED)}
"""


def json_str(s: str) -> str:
    return '"' + s.replace('"', '\\"') + '"'


FAMILY_FEATURES = f"""\
schema: 2
port: ports/libbacktrace--ianlancetaylor
version: "{VERSION}"
version_range: "{V_RANGE}"
license: "{LICENSE}"
homepage: "https://github.com/ianlancetaylor/libbacktrace"
description: "GNU libbacktrace: C library for stack backtrace & file/line symbolization (atomized family)"
abi_surface: c
compat_ring: 2
default_mode: source
modes:
  source:
    scope: store
    portable: true
    mutates_host: false
    source:
      url: "{PIN_URL}"
      sha256: "{PIN_SHA}"
      strip: 1
    build_dependencies:
      - "plugins/toolchain/c-toolchain"
      - "plugins/systems/cc"
      - "plugins/recipe"
    consume_dependencies: []
    runtime_dependencies: []
  external:
    scope: system
    portable: false
    mutates_host: false
    build_dependencies:
      - "plugins/channels/external"
    runtime_dependencies: []
    probe:
      env: ["LIBBACKTRACE_HOME"]
      binaries: []
      optional_binaries: []
      version_cmd: []
      version_pattern: ".*"
features: {{}}
"""

FAMILY_BUILD = """\
local common = load_local("_common.lua")
return common.libbacktrace()
"""

FAMILY_META_LUA_APPEND = """
function M.meta()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            local src = macros.source or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256 }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            return atomic_of(ctx, macros).build_meta(ctx, macros)
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            return atomic_of(ctx, macros).formal_meta(ctx, macros)
        end,
    }
end
"""


def emit() -> None:
    os.makedirs(FAM, exist_ok=True)
    with open(os.path.join(FAM, "platform_macros.yaml"), "w") as f:
        f.write(platform_macros_yaml())
    with open(os.path.join(FAM, "_common.lua"), "w") as f:
        f.write(COMMON_LUA)
    member_block = "    consume_dependencies:\n" + "\n".join(
        f'      - "ports/libbacktrace--ianlancetaylor/{n}"' for n in ATOMS) + "\n    runtime_dependencies: []"
    fam = FAMILY_FEATURES.replace("    consume_dependencies: []\n    runtime_dependencies: []", member_block)
    with open(os.path.join(FAM, "features.yaml"), "w") as f:
        f.write(fam)
    with open(os.path.join(FAM, "build.lua"), "w") as f:
        f.write(FAMILY_BUILD)
    with open(os.path.join(FAM, "use.lua"), "w") as f:
        f.write(USE_LEAF)
    for name, a in ATOMS.items():
        d = os.path.join(FAM, name)
        os.makedirs(d, exist_ok=True)
        def _srcs_of(a):
            if "sources" in a:
                return [e["src"] if isinstance(e, dict) else e for e in a["sources"]]
            return a["files"]
        extracts = "\n".join(f'        - "*/{x}"' for x in dict.fromkeys(_srcs_of(a)))
        if name == "headers":
            consume = " []"
            exports = "true"
            build = BUILD_HEADERS
        else:
            deps = ["ports/libbacktrace--ianlancetaylor/headers"] + [
                f"ports/libbacktrace--ianlancetaylor/{x}" for x in a["deps"] if x != "headers"]
            consume = "\n" + "\n".join(f'      - "{x}"' for x in deps)
            exports = "false"
            build = BUILD_LEAF
        with open(os.path.join(d, "features.yaml"), "w") as f:
            f.write(FEATURES_LEAF.format(
                name=name, version=VERSION, vrange=V_RANGE, license=LICENSE,
                desc=a["desc"], url=PIN_URL, sha=PIN_SHA,
                extracts=extracts, consume=consume, exports=exports))
        with open(os.path.join(d, "build.lua"), "w") as f:
            f.write(build)
        with open(os.path.join(d, "use.lua"), "w") as f:
            f.write(USE_LEAF)
    print(f"emitted {len(ATOMS) + 1} ports -> {FAM}")


def audit() -> int:
    claimed = []
    claimants = {}
    for name, a in ATOMS.items():
        for e in a.get("sources", a.get("files", [])):
            f = e["src"] if isinstance(e, dict) else e
            claimed.append(f)
            claimants.setdefault(f, []).append((name, e, tuple(a.get("defines", []))))
    dup = [f for f in claimed if claimed.count(f) > 1]
    # shared-file §7.0.4 cluster split is legal when every claimant selects the same
    # patch doc and every claimant defines a distinct cluster macro
    bad = []
    for f in sorted(set(dup)):
        cs = claimants[f]
        patches = {e.get("patch") if isinstance(e, dict) else None for _, e, _ in cs}
        defs = [d for _, _, d in cs]
        if len(patches) != 1 or None in patches or len(set(defs)) != len(defs) or not all(defs):
            bad.append(f)
    if bad:
        print("FAIL overlap:", bad)
        return 1
    tests = {"allocfail.c", "btest.c", "edtest.c", "edtest2.c", "mdtest.c", "mtest.c",
             "stest.c", "strippedtest.c", "ttest.c", "unittest.c", "xztest.c", "zstdtest.c",
             "ztest.c", "testlib.c", "testlib.h", "test_format.c"}
    upstream_c = sorted(x for x in os.listdir(os.environ.get("LB_SRC", os.path.join(ROOT, ".granularity", "lb")))
                        if x.endswith((".c", ".h")) and x not in tests)
    missing = [f for f in upstream_c if f not in claimed]
    print("claimed:", len(claimed), "unique:", len(set(claimed)))
    if missing:
        print("NOT OWNED (production files):", missing)
        return 1
    print("coverage OK: 0 unowned production TUs; shared-file splits patch-consistent & macro-distinct")
    return 0


if __name__ == "__main__":
    if "--audit" in sys.argv:
        sys.exit(audit())
    emit()
