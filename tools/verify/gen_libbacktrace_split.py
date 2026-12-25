#!/usr/bin/env python3
"""gen_libbacktrace_split.py - ATOMIC_GRANULARITY G1/§7.0.4 split generator.

Reads the pinned libbacktrace upstream source (dwarf.c, elf.c) and emits the
declarative anchored patches that cut each multi-function file into per-atom
guarded regions:

  * every atom compiles the SAME patched copy with its own LBT_* define;
  * cross-cluster functions lose `static` (de-static export rules);
  * an injected prototype block declares every exported symbol.

Function->cluster map below is the result of a line-by-line review of the
pinned source (0b9b49c): each entry names the minimal single functional unit
the functions implement (G1).  Rules carry min_matches=max_matches=1 and the
generator asserts find-text uniqueness in the source before emitting.

Usage:
  python3 tools/verify/gen_libbacktrace_split.py <srcdir> <outdir>
"""
import os
import re
import sys

# ---- G1 function->cluster map (line-by-line review of pinned 0b9b49c) ----
DWARF_CLUSTERS = [
    # (cluster, [functions in file order]) -- regions = contiguous runs
    ("dwarf-buf", ["xstrnlen", "dwarf_buf_error", "require", "advance", "read_string",
                   "read_byte", "read_sbyte", "read_uint16", "read_uint24", "read_uint32",
                   "read_uint64", "read_offset", "read_address", "is_highest_address",
                   "read_uleb128", "read_sleb128", "leb128_len", "read_initial_length"]),
    ("dwarf-lookup", ["call_callback"]),
    ("dwarf-attr", ["free_abbrevs", "read_attribute", "resolve_string", "resolve_addr_index"]),
    ("dwarf-index", ["units_search", "find_unit", "function_addrs_compare",
                     "function_addrs_search", "add_unit_addr", "unit_addrs_compare",
                     "unit_addrs_search", "resolve_unit_addrs_overlap_walk",
                     "resolve_unit_addrs_overlap"]),
    ("dwarf-lines", ["line_compare", "line_search"]),
    ("dwarf-abbrev", ["abbrev_compare", "read_abbrevs", "lookup_abbrev"]),
    ("dwarf-ranges", ["update_pcrange", "add_low_high_range", "add_ranges_from_ranges",
                      "add_ranges_from_rnglists", "add_ranges", "find_address_ranges",
                      "build_address_map"]),
    ("dwarf-lines", ["add_line", "free_line_header", "read_v2_paths", "read_lnct",
                     "read_line_header_format_entries", "read_line_header",
                     "read_line_program", "read_line_info"]),
    ("dwarf-function", ["read_referenced_name_from_attr", "read_referenced_name",
                        "add_function_range", "read_function_entry", "read_function_info",
                        "report_inlined_functions"]),
    ("dwarf-lookup", ["dwarf_lookup_pc", "dwarf_fileline", "build_dwarf_data",
                      "backtrace_dwarf_add"]),
]

ELF_CLUSTERS = [
    ("elf-io", ["xstrnlen"]),
    ("elf-debuglink", ["xlstat", "xreadlink"]),
    ("elf-io", ["elf_get_view", "elf_release_view"]),
    ("elf-crc", ["elf_crc32", "elf_crc32_file"]),
    ("elf-syms", ["elf_nosyms", "backtrace_syminfo_to_full_callback_moredata",
                  "elf_nodebug", "elf_symbol_compare", "elf_symbol_search",
                  "elf_initialize_syminfo", "elf_add_syminfo_data", "elf_syminfo"]),
    ("elf-debuglink", ["elf_is_symlink", "elf_readlink", "elf_open_debugfile_by_buildid",
                       "elf_try_debugfile", "elf_find_debugfile_by_debuglink",
                       "elf_open_debugfile_by_debuglink"]),
    ("elf-zlib", ["elf_uncompress_failed", "elf_fetch_bits", "elf_fetch_bits_backward",
                  "elf_fetch_backward_init", "elf_zlib_inflate_table", "elf_zlib_inflate",
                  "elf_zlib_verify_checksum", "elf_zlib_inflate_and_verify"]),
    ("elf-zstd", ["elf_zstd_build_fse", "elf_zstd_read_fse", "elf_zstd_make_literal_baseline_fse",
                  "elf_zstd_make_offset_baseline_fse", "elf_zstd_make_match_baseline_fse",
                  "print_table", "elf_zstd_read_huff", "elf_zstd_read_literals",
                  "elf_zstd_unpack_seq_decode", "elf_zstd_decompress_frame",
                  "elf_zstd_decompress"]),
    ("elf-uncompress", ["elf_uncompress_zdebug", "elf_uncompress_chdr",
                        "backtrace_uncompress_zdebug", "backtrace_uncompress_zstd"]),
    ("elf-lzma", ["elf_lzma_varint", "elf_lzma_range_normalize", "elf_lzma_bit",
                  "elf_lzma_integer", "elf_lzma_reverse_integer", "elf_lzma_len",
                  "elf_uncompress_lzma_block", "elf_uncompress_lzma",
                  "backtrace_uncompress_lzma"]),
    ("elf-file", ["dl_iterate_phdr", "elf_add", "phdr_callback", "backtrace_initialize"]),
]

# Cross-cluster exports (callee cluster -> symbols other clusters call);
# computed by tools/verify analysis of call edges, kept explicit as the
# de-static contract.
DWARF_EXPORTS = {
    # cross-cluster reference closure (incl. callback-style references)
    "dwarf-buf": ["advance", "dwarf_buf_error", "is_highest_address", "leb128_len",
                  "read_address", "read_byte", "read_initial_length", "read_offset",
                  "read_sbyte", "read_sleb128", "read_string", "read_uint16",
                  "read_uint24", "read_uint32", "read_uint64", "read_uleb128"],
    "dwarf-attr": ["free_abbrevs", "read_attribute", "resolve_string", "resolve_addr_index"],
    "dwarf-abbrev": ["lookup_abbrev", "read_abbrevs"],
    "dwarf-index": ["add_unit_addr", "find_unit", "function_addrs_compare",
                    "function_addrs_search", "resolve_unit_addrs_overlap",
                    "unit_addrs_compare", "unit_addrs_search"],
    "dwarf-lines": ["free_line_header", "line_search", "read_line_info"],
    "dwarf-ranges": ["add_ranges", "build_address_map", "update_pcrange"],
    "dwarf-function": ["read_function_info", "report_inlined_functions"],
    "dwarf-lookup": ["call_callback"],
}

ELF_EXPORTS = {
    "elf-io": ["elf_get_view", "elf_release_view"],
    "elf-crc": ["elf_crc32", "elf_crc32_file"],
    "elf-syms": ["elf_add_syminfo_data", "elf_initialize_syminfo", "elf_nodebug",
                 "elf_nosyms", "elf_syminfo"],
    "elf-debuglink": ["elf_open_debugfile_by_buildid", "elf_open_debugfile_by_debuglink"],
    "elf-zlib": ["elf_fetch_bits", "elf_fetch_bits_backward", "elf_fetch_backward_init",
                 "elf_uncompress_failed", "elf_zlib_inflate_and_verify"],
    "elf-zstd": ["elf_zstd_decompress"],
    "elf-uncompress": ["elf_uncompress_chdr", "elf_uncompress_zdebug"],
    "elf-lzma": ["elf_uncompress_lzma"],
    "elf-file": [],
}

PREFIX = {"dwarf": "LBT_DWARF", "elf": "LBT_ELF"}

def parse_functions(path):
    """-> {name: {static_line, name_line, end_line, sig}} for every top-level fn."""
    lines = open(path).read().splitlines()
    out = {}
    for i, l in enumerate(lines):
        m = re.match(r"^([a-zA-Z_]\w*)\s*\(", l)
        if not m or l.rstrip().endswith(";"):
            continue
        name = m.group(1)
        if name in ("if", "for", "while", "switch", "return", "sizeof", "defined"):
            continue
        # static? walk back over the return-type line(s), crossing attribute
        # decorations and preprocessor conditionals that belong to the signature
        st = i
        while st > 0:
            prev = lines[st - 1]
            ps = prev.strip()
            if not ps or ps.endswith(";") or ps.endswith("}") or ps.endswith("{"):
                break
            if ps.startswith("#") or "__attribute__" in ps:
                st -= 1
                continue
            if re.match(r"^(static\s+)?[\w\s\*]+$", prev) and "(" not in prev:
                st -= 1
                continue
            break
        # brace match (track first brace line for the full signature)
        j, depth, started, bl = i, 0, False, None
        while j < len(lines):
            depth += lines[j].count("{") - lines[j].count("}")
            if "{" in lines[j] and not started:
                started, bl = True, j
            if started and depth == 0:
                break
            j += 1
        sig_lines = list(lines[st:bl]) if bl is not None else list(lines[st:i + 1])
        if bl is not None and "{" in lines[bl]:
            tail = lines[bl].split("{")[0].rstrip()
            if tail:
                sig_lines.append(tail)
        sig = "\n".join(sig_lines)
        out.setdefault(name, {"static_line": st, "name_line": i, "end_line": j, "sig": sig,
                              "has_static": lines[st].lstrip().startswith("static")})
    return out, lines


def unique_find(text, lines, s, e, name, after=2):
    """Build a find-text window around lines[s..e] and assert uniqueness.
    `after` caps how far the window may extend BELOW line e (use 0 to never
    cross into the next function's territory)."""
    window = 2
    while True:
        a, b = max(0, s - window), min(len(lines), e + 1 + after)
        cand = "\n".join(lines[a:b])
        if text.count(cand) == 1:
            return cand
        window += 1
        if window > 60:
            sig = "\n".join(lines[s:e + 1])
            assert text.count(sig) == 1, "no unique anchor for " + name
            return sig


def emit_doc(src_name, path, clusters, exports, macro_prefix, out_path):
    text = open(path).read()
    funcs, lines = parse_functions(path)
    owner = {}
    for c, names in clusters:
        for n in names:
            assert n in funcs, "cluster %s: unknown function %s" % (c, n)
            owner[n] = c
    owner = {}
    for c, fns in clusters:
        for f in fns:
            owner[f] = c
    missing = [f for f in owner if f not in funcs]
    assert not missing, "unparsed functions: %s" % missing

    # region runs: contiguous functions with the same cluster in file order
    order = sorted(owner, key=lambda f: funcs[f]["static_line"])
    runs = []
    for f in order:
        c = owner[f]
        gap_ok = True
        if runs and runs[-1][0] == c:
            prev_end = funcs[runs[-1][1][-1]]["end_line"]
            in_block = False
            for gl in lines[prev_end + 1:funcs[f]["static_line"]]:
                s = gl.strip()
                if in_block:
                    if "*/" in s:
                        in_block = False
                    continue
                if not s or s.startswith("//"):
                    continue
                if s.startswith("/*"):
                    if "*/" not in s:
                        in_block = True
                    continue
                gap_ok = False
                break
        if runs and runs[-1][0] == c and gap_ok:
            runs[-1][1].append(f)
        else:
            runs.append([c, [f]])

    rules = []
    # 1. prototype block for every exported symbol (strip static from sig)
    protos = []
    fwd = set()
    for c, syms in exports.items():
        for s in syms:
            sig = funcs[s]["sig"]
            assert funcs[s]["has_static"], s
            sig2 = re.sub(r"^static\s+", "", sig)
            for st in re.findall(r"struct\s+(\w+)\s*\*", sig2):
                fwd.add(st)
            protos.append(sig2 + ";")
    fwd_block = "\n".join("struct %s;" % s for s in sorted(fwd))
    proto_block = ("/* gcpkg §7.0.4 split: cross-atom exports */\n" + fwd_block + "\n"
                   + "\n".join(protos))

    first = runs[0][1][0]
    fsig = funcs[first]["sig"]
    assert text.count(fsig) == 1
    # guard open for the first run
    rules.append({
        "desc": "guard open for first region %s" % runs[0][0],
        "find": fsig,
        "replace": "#if defined(%s_%s)\n" % (macro_prefix, runs[0][0].upper().replace("-", "_")) + fsig,
        "min_matches": 1, "max_matches": 1,
    })
    # prototype injection goes with the FIRST run that owns an exported symbol
    # (after all shared struct/enum decls, outside guards); assert no earlier
    # run calls any exported symbol.
    exported_all = set()
    for syms in exports.values():
        exported_all.update(syms)
    inj = None
    for k, (c, fns) in enumerate(runs):
        if any(f in exported_all for f in fns):
            inj = k
            break
    assert inj is not None
    inj_line = funcs[runs[inj][1][0]]["static_line"]
    for f, meta in funcs.items():
        if meta["static_line"] >= inj_line:
            continue
        body = "\n".join(lines[meta["static_line"]:meta["end_line"] + 1])
        for g in exported_all:
            if g != f and re.search(r"\b" + g + r"\s*\(", body):
                assert False, "pre-injection call to exported %s from %s" % (g, f)
    first_exp = runs[inj][1][0]
    fsig3 = funcs[first_exp]["sig"]
    assert text.count(fsig3) == 1
    rules.append({
        "desc": "inject prototypes for cross-atom exports before %s" % first_exp,
        "find": fsig3,
        "replace": proto_block + "\n#if defined(%s_%s)\n" % (macro_prefix, runs[inj][0].upper().replace("-", "_")) + fsig3,
        "min_matches": 1, "max_matches": 1,
    })

    # 2. per-run guard open (before first fn) and close (after last fn);
    #    shared regions between runs stay OUTSIDE all guards.
    for k, (c, fns) in enumerate(runs):
        macro = "%s_%s" % (macro_prefix, c.upper().replace("-", "_"))
        if k > 0 and k != inj:
            first = fns[0]
            fsig2 = funcs[first]["sig"]
            assert text.count(fsig2) == 1
            rules.append({
                "desc": "guard open %s (%s)" % (c, first),
                "find": fsig2,
                "replace": "#if defined(%s)\n" % macro + fsig2,
                "min_matches": 1, "max_matches": 1,
            })
        last = fns[-1]
        le = funcs[last]["end_line"]
        tail = unique_find(text, lines, le, le, last + "/end", after=0)
        rules.append({
            "desc": "guard close %s after %s" % (c, last),
            "find": tail,
            "replace": tail + "\n#endif /* %s */" % macro,
            "min_matches": 1, "max_matches": 1,
        })

    # 4. de-static exports
    for c, syms in exports.items():
        for s in syms:
            sig = funcs[s]["sig"]
            assert funcs[s]["has_static"], s
            sig2 = re.sub(r"^static\s+", "", sig)
            assert text.count(sig) == 1, "sig not unique: " + s
            rules.append({
                "desc": "de-static export %s (%s)" % (s, c),
                "find": sig,
                "replace": sig2,
                "min_matches": 1, "max_matches": 1,
            })

    with open(out_path, "w") as fh:
        fh.write("# §7.0.4 split of %s (libbacktrace 0b9b49c) by function (G1 line review).\n" % src_name)
        fh.write("# Every atom compiles the same patched copy; its %s_<CLUSTER> define selects the code it owns.\n" % macro_prefix)
        fh.write("schema: 1\n")
        fh.write("source_file: \"%s\"\n" % src_name)
        fh.write("rules:\n")
        for r in rules:
            fh.write("  - desc: \"%s\"\n" % r["desc"])
            fh.write("    find: |-\n")
            for ln in r["find"].splitlines():
                fh.write("      " + ln + "\n")
            fh.write("    replace: |-\n")
            for ln in r["replace"].splitlines():
                fh.write("      " + ln + "\n")
            fh.write("    min_matches: 1\n")
            fh.write("    max_matches: 1\n")
    return runs


def main():
    srcdir = sys.argv[1]
    outdir = sys.argv[2]
    os.makedirs(outdir, exist_ok=True)
    r1 = emit_doc("dwarf.c", os.path.join(srcdir, "dwarf.c"), DWARF_CLUSTERS, DWARF_EXPORTS,
                  PREFIX["dwarf"], os.path.join(outdir, "dwarf.yaml"))
    r2 = emit_doc("elf.c", os.path.join(srcdir, "elf.c"), ELF_CLUSTERS, ELF_EXPORTS,
                  PREFIX["elf"], os.path.join(outdir, "elf.yaml"))
    print("dwarf regions:", [(c, len(f)) for c, f in r1])
    print("elf regions:", [(c, len(f)) for c, f in r2])
    print("emitted ->", outdir)


if __name__ == "__main__":
    main()
