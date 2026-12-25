#!/usr/bin/env python3
"""Direct machine proof for the libcpp atomic split (task 6).

  python3 tools/verify/libcpp_split_proof.py <gccsrc> <work>

Compile 14 engine units + 2 generator TUs -> per-unit .a -> thin assembly
libcpp.a -> C++ smoke with one force-link anchor per unit + a real
preprocessor pass (reader lifecycle, macro expansion, #if expr, deps).
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402
import gen_libiberty_split as GI  # noqa: E402

P = G.PACKAGES["libcpp"]

CONFIG_BODY = """\
#ifndef GCPKG_SHIM_CONFIG_H
#define GCPKG_SHIM_CONFIG_H
#define HAVE_ALLOCA 1
#define HAVE_ALLOCA_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STDIO_H 1
#define HAVE_STRING_H 1
#define HAVE_STRINGS_H 1
#define HAVE_MEMORY_H 1
#define HAVE_UNISTD_H 1
#define HAVE_STDINT_H 1
#define HAVE_INTTYPES_H 1
#define HAVE_LIMITS_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_SYS_STAT_H 1
#define HAVE_TIME_H 1
#define HAVE_FCNTL_H 1
#define HAVE_DECL_BASENAME 1
#define HAVE_DECL_ABORT 1
#define HAVE_DECL_ASPRINTF 1
#define HAVE_DECL_ERRNO 1
#define HAVE_DECL_GETC_UNLOCKED 1
#define SIZEOF_SHORT 2
#define SIZEOF_INT 4
#define SIZEOF_LONG 8
#define SIZEOF_LONG_LONG 8
#define SIZEOF_VOID_P 8
#define LOCALEDIR "/usr/share/locale"
#include <stdio.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <stdlib.h>
#include <string.h>
#include <memory.h>
#include <strings.h>
#include <inttypes.h>
#include <stdint.h>
#include <unistd.h>
#include <limits.h>
#include <time.h>
#include <fcntl.h>
#endif
"""

SMOKE_CXX = """\
#include "config.h"
#include "system.h"
#include "internal.h"
#include "mkdeps.h"
#include "symtab.h"
#include <cstdio>
#include <cstring>

// embedder-provided client hooks (documented contracts: system.h fancy_abort,
// line-map.h linemap_client_expand_location_to_spelling_point)
void fancy_abort (const char *, int, const char *) {
  _exit (2);
}
expanded_location linemap_client_expand_location_to_spelling_point (const line_maps *, location_t loc, enum location_aspect) {
  expanded_location x;
  x.file = 0;
  x.line = 0;
  x.column = 0;
  x.data = 0;
  x.sysp = 0;
  return x;
}

// force-link anchors: one exported surface per unit (14/14)
static void *volatile anchors[14];
static void my_file_change (cpp_reader *, const line_map_ordinary *) {}
static size_t my_round (size_t s) { return s; }

int main() {
  anchors[0] = (void*)&_cpp_convert_input;            // charset
  anchors[1] = (void*)&_cpp_bracket_include;          // directives
  anchors[2] = (void*)&cpp_diagnostic_get_current_location; // errors
  anchors[3] = (void*)&_cpp_expand_op_stack;          // expr
  anchors[4] = (void*)&_cpp_cleanup_files;            // files
  anchors[5] = (void*)&_cpp_destroy_hashtable;        // identifiers
  anchors[6] = (void*)&_cpp_restore_special_builtin;  // init
  anchors[7] = (void*)&_cpp_aligned_alloc;            // lex
  anchors[8] = (void*)&linemap_add_macro_token;       // line-map
  anchors[9] = (void*)&_cpp_arguments_ok;             // macro
  anchors[10] = (void*)&deps_write;                   // mkdeps
  anchors[11] = (void*)&cpp_read_state;               // pch
  anchors[12] = (void*)&ht_destroy;                   // symtab
  anchors[13] = (void*)&_cpp_copy_replacement_text;   // traditional

  // real preprocessor pass: reader lifecycle + macro + #if expr + tokens
  class line_maps lm;
  linemap_init(&lm, 0);
  lm.m_round_alloc_size = my_round;   // client hook: round_alloc_size (linemap_init leaves it NULL)
  cpp_reader *r = cpp_create_reader(CLK_GNUC89, nullptr, &lm);
  cpp_get_callbacks(r)->file_change = my_file_change;
  static cpp_dir qd, bd;
  qd.name = (char*)"."; qd.len = 1; qd.sysp = 0; qd.user_supplied_p = true;
  bd = qd;
  cpp_set_include_chains(r, &qd, &bd, 0, 0);
  const char *path = "smoke_input.c";
  FILE *f = fopen(path, "w");
  fputs("#define FOO 42\\n#if 1 + 2 == 3\\nint v = FOO;\\n#endif\\n", f);
  fclose(f);

  if (!cpp_read_main_file(r, path)) {
    fprintf(stderr, "read_main_file failed\\n");
    return 1;
  }

  int ntokens = 0, nnum = 0;
  for (;;) {
    const cpp_token *t = cpp_get_token(r);
    if (t->type == CPP_EOF) break;
    if (t->type == CPP_NUMBER) ++nnum;
    if (++ntokens > 10000) { fprintf(stderr, "runaway\\n"); return 1; }
  }
  if (ntokens == 0 || nnum == 0) {
    fprintf(stderr, "empty token stream (%d)\\n", ntokens);
    return 1;
  }

  // mkdeps unit runtime: dependency bookkeeping + write-out
  CPP_OPTION(r, deps.style) = DEPS_USER;   // cpp_get_deps lazily creates only when style != DEPS_NONE
  class mkdeps *d = cpp_get_deps(r);
  deps_add_target(d, "smoke_input.o", 0);
  deps_add_dep(d, "smoke_input.c");
  deps_write(r, stdout, 72);

  // pch unit surface (state save on the finished reader)
  FILE *st = fopen("smoke_state", "wb");
  cpp_write_pch_state(r, st);
  fclose(st);

  cpp_finish(r, nullptr);
  cpp_destroy(r);
  if (anchors[0] == nullptr) return 1; // keep anchors live
  printf("LIBCPP SMOKE OK %d %d\\n", ntokens, nnum);
  return 0;
}
"""


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def main():
    groot_src, work = sys.argv[1], sys.argv[2]
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    for alias in ("config.h", "gstdint.h", "cc1plugin-config.h", "localedir.h"):
        open(os.path.join(work, alias), "w").write(CONFIG_BODY)

    inc = [work, os.path.join(groot_src, "include"),
           os.path.join(groot_src, "libcpp"), os.path.join(groot_src, "libcpp", "include")]

    unit_arcs = {}
    for name, _desc, _deps, tus in P["units"]:
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        objs = []
        for tu in tus:
            src = os.path.join(groot_src, "libcpp", tu)
            obj = os.path.join(adir, tu.replace(".cc", ".o"))
            cmd = ["g++", "-c", "-O1", "-std=gnu++17", "-DHAVE_CONFIG_H"]
            for d in inc:
                cmd += ["-I", d]
            cmd += [src, "-o", obj]
            r = run(cmd)
            if r.returncode != 0:
                print("FAIL compile", name, tu)
                print(r.stderr[:2000])
                return 1
            objs.append(obj)
        arc = os.path.join(work, "libcpp-%s.a" % name)
        run(["ar", "rcs", arc] + objs)
        unit_arcs[name] = arc
        print("unit", name, "(%d TU)" % len(tus))

    # generator TUs (kind data payloads: compile-proof in the harness, gcc-genattr precedent)
    for name, _desc, tus in P["data_units"]:
        for tu in tus:
            src = os.path.join(groot_src, "libcpp", tu)
            obj = os.path.join(work, "gen-" + tu.replace(".cc", ".o"))
            cmd = ["g++", "-c", "-O1", "-std=gnu++17", "-DHAVE_CONFIG_H"]
            for d in inc:
                cmd += ["-I", d]
            cmd += [src, "-o", obj]
            r = run(cmd)
            if r.returncode != 0:
                print("FAIL compile generator", name, tu)
                print(r.stderr[:2000])
                return 1
            print("generator", name, "compiles")

    # thin assembly like assemble_library
    merge = os.path.join(work, "merge")
    os.makedirs(merge)
    flat = []
    for idx, (name, _d, _dep, _t) in enumerate(P["units"]):
        sub = os.path.join(merge, "a%03d" % idx)
        os.makedirs(sub)
        run(["ar", "x", os.path.abspath(unit_arcs[name])], cwd=sub)
        for fn in sorted(os.listdir(sub)):
            if fn.endswith(".o"):
                dst = os.path.join(merge, "a%03d_%s" % (idx, fn))
                shutil.move(os.path.join(sub, fn), dst)
                flat.append(dst)
    libcpp_a = os.path.join(work, "libcpp.a")
    for i in range(0, len(flat), 80):
        run(["ar", "rcs" if i == 0 else "rs", libcpp_a] + flat[i:i + 80])
    print("assembled", libcpp_a, os.path.getsize(libcpp_a), "bytes,", len(flat), "objects")

    # libiberty cross-dependency closure (real link closure from the frozen cross edges)
    need = set()
    for v in P.get("external", {}).values():
        need.update(v)
    changed = True
    gi_deps = {n: set(deps) for n, _d, deps in GI.UNITS}
    while changed:
        changed = False
        for n in list(need):
            for d in gi_deps.get(n, ()):
                if d not in need:
                    need.add(d)
                    changed = True
    ib_objs = []
    ib_dir = os.path.join(work, "iberty")
    os.makedirs(ib_dir)
    for n in sorted(need):
        for tu in GI.unit_tus(n):
            src = os.path.join(groot_src, "libiberty", tu)
            obj = os.path.join(ib_dir, n + "_" + tu.replace(".c", ".o"))
            cmd = ["gcc", "-c", "-O1", "-std=gnu99", "-DHAVE_CONFIG_H",
                   "-I", work, "-I", os.path.join(groot_src, "include")]
            cmd += [src, "-o", obj]
            r = run(cmd)
            if r.returncode != 0:
                print("FAIL compile libiberty", n, tu)
                print(r.stderr[:1500])
                return 1
            ib_objs.append(obj)
    iberty_a = os.path.join(work, "libiberty-support.a")
    run(["ar", "rcs", iberty_a] + ib_objs)
    print("libiberty closure: %d units, %d objects" % (len(need), len(ib_objs)))

    smoke = os.path.join(work, "smoke.cc")
    open(smoke, "w").write(SMOKE_CXX)
    so = os.path.join(work, "smoke.o")
    cmd = ["g++", "-O1", "-std=gnu++17", "-DHAVE_CONFIG_H"]
    for d in inc:
        cmd += ["-I", d]
    cmd += ["-c", smoke, "-o", so]
    r = run(cmd)
    if r.returncode != 0:
        print("FAIL compile smoke")
        print(r.stderr[:3000])
        return 1
    exe = os.path.join(work, "smoke")
    r = run(["g++", "-o", exe, so, libcpp_a, iberty_a])
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work)
    if r.returncode != 0 or "LIBCPP SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-1500:], r.stderr[-1500:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units + %d generators compile, assemble, link and run"
          % (len(P["units"]), len(P["data_units"])))
    return 0


if __name__ == "__main__":
    sys.exit(main())
