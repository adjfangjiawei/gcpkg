#!/usr/bin/env python3
"""libiberty_split_proof.py — host-gcc direct proof of the libiberty atom split.

For each unit atom: compile its TUs (family config.h semantics) -> unit archive.
Then thin-assemble `libiberty.a` exactly like plugins/recipe/atomic.lua's
assemble_library (isolated unpack + re-archive), link a smoke that exercises one
public API of many units (incl. cross-unit chains: cplus_demangle -> cp/d/rust
demanglers, pexecute -> pex, xasprintf -> xvasprintf -> vprintf-support), run it.

Usage: python3 tools/verify/libiberty_split_proof.py <gccsrc> <workdir>
  gccsrc = directory holding libiberty/ and include/ (the extracted gcc subtree)
"""
import os
import re
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_libiberty_split as G

CONFIG_DEFINES_SRC = "ports/gcc--gnu/platform_macros.yaml"


def render_config(groot, work):
    t = open(os.path.join(groot, CONFIG_DEFINES_SRC)).read()
    m = re.search(r"rendered_headers:\n  config_h:\n(?:.*\n)*?    defines:\n((?:      .+\n)+)", t)
    lines = ["#ifndef GCPKG_SHIM_CONFIG_H", "#define GCPKG_SHIM_CONFIG_H"]
    for ln in m.group(1).splitlines():
        k, v = ln.strip().split(":", 1)
        v = v.strip()
        if v.startswith('"') and v.endswith('"'):
            v = v[1:-1].replace('\\"', '"')
        lines.append("#define %s %s" % (k, v) if v else "#define %s" % k)
    lines.append("""#include <stdio.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <stdlib.h>
#include <string.h>
#include <memory.h>
#include <strings.h>
#include <inttypes.h>
#include <stdint.h>
#include <unistd.h>
#include <limits.h>""")
    lines.append("#endif")
    open(os.path.join(work, "config.h"), "w").write("\n".join(lines) + "\n")


SMOKE_C = r"""#include "config.h"
#include "libiberty.h"
#include "hashtab.h"
#include "fibheap.h"
#include "splay-tree.h"
#include "objalloc.h"
#include "partition.h"
#include "dyn-string.h"
#include "simple-object.h"
#include "md5.h"
#include "sha1.h"
#include "xregex.h"
#include "demangle.h"
#include <stdio.h>
#include <string.h>
#include <assert.h>
#include <fcntl.h>
#include <unistd.h>

int main(void) {
  /* x* chain */
  char *s = xstrdup("libiberty");
  char *t = xasprintf("%s-%d", s, 42);
  assert(strcmp(t, "libiberty-42") == 0);

  /* demangler hub -> cp-demangle (+ d/rust via cplus_demangle dispatch) */
  char *d1 = cplus_demangle("_Z3foov", DMGL_GNU_V3 | DMGL_ANSI | DMGL_PARAMS);
  assert(d1 && strcmp(d1, "foo()") == 0);
  char *d2 = rust_demangle("_RNvNtCs1234_5crate3foo3bar", DMGL_GNU_V3);
  (void)d2;

  /* containers */
  htab_t h = htab_create(16, htab_hash_string, htab_eq_string, (htab_del)0);
  (void)htab_find_slot(h, "k", INSERT);
  htab_delete(h);
  struct fibheap *fh = fibheap_new();
  fibheap_delete(fh);
  splay_tree st = splay_tree_new(splay_tree_compare_ints, 0, 0);
  splay_tree_delete(st);
  struct objalloc *oa = objalloc_create();
  objalloc_free(oa);
  struct partition_def *p = partition_new(4);
  partition_print(p, stdout);
  partition_delete(p);

  /* paths & temp files */
  const char *tmpd = choose_tmpdir();
  assert(tmpd && tmpd[0]);
  char *tf = make_temp_file("gcpkg-iberty-proof");
  assert(tf);
  unlink(tf);

  /* regex */
  struct re_pattern_buffer re;
  struct re_registers regs;
  memset(&re, 0, sizeof re);
  memset(&regs, 0, sizeof regs);
  re_set_syntax(RE_SYNTAX_POSIX_EXTENDED);
  const char *err = re_compile_pattern("a+[b]", 5, &re);
  assert(err == 0);

  /* hashes */
  struct md5_ctx m5;
  md5_init_ctx(&m5);
  md5_process_bytes("abc", 3, &m5);
  unsigned char d5[16];
  md5_finish_ctx(&m5, d5);

  /* pexecute over pex */
  {
    char *errmsg, *errname;
    char *args[] = { "sh", "-c", "exit 7", 0 };
    int pid = pexecute("/bin/sh", args, "sh", 0, &errmsg, &errname, PEXECUTE_SEARCH);
    int status = 0;
    if (pid != -1) pwait(pid, &status, 0);
  }

  /* simple-object core dispatch (vtable must resolve all 4 backends) */
  {
    int fd = open("/bin/sh", 0);
    if (fd >= 0) {
      const char *err3 = 0;
      int e = 0;
      simple_object_read *sobj = simple_object_start_read(fd, 0, 0, &err3, &e);
      (void)sobj;
      close(fd);
    }
  }

  printf("IBERTY SMOKE OK %s %s\n", t, d1);
  return 0;
}
"""


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def main():
    groot_src, work = sys.argv[1], sys.argv[2]
    groot = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    render_config(groot, work)

    inc = [work, os.path.join(groot_src, "include"),
           os.path.join(groot_src, "libiberty"), os.path.join(groot_src, "libiberty", "include")]

    units, all_objs = [], []
    for name, desc, deps in G.UNITS:
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        objs = []
        for tu in G.unit_tus(name):
            src = os.path.join(groot_src, "libiberty", tu)
            obj = os.path.join(adir, tu.replace(".c", ".o"))
            cmd = ["gcc", "-c", "-O1", "-std=gnu99", "-DHAVE_CONFIG_H"]
            for d in inc:
                cmd += ["-I", d]
            cmd += [src, "-o", obj]
            r = run(cmd)
            if r.returncode != 0:
                print("FAIL compile", name, tu)
                print(r.stderr[:2000])
                return 1
            objs.append(obj)
        arc = os.path.join(work, "libiberty-%s.a" % name)
        run(["ar", "rcs", arc] + objs)
        units.append((name, arc))
        all_objs.extend(objs)
        print("unit", name, "(%d TU)" % len(objs))

    # thin assembly exactly like assemble_library: isolated unpack + rename + re-archive
    merge = os.path.join(work, "merge")
    os.makedirs(merge)
    flat = []
    for idx, (name, arc) in enumerate(units):
        sub = os.path.join(merge, "a%03d" % idx)
        os.makedirs(sub)
        run(["ar", "x", os.path.abspath(arc)], cwd=sub)
        for fn in sorted(os.listdir(sub)):
            if fn.endswith(".o"):
                dst = os.path.join(merge, "a%03d_%s" % (idx, fn))
                shutil.move(os.path.join(sub, fn), dst)
                flat.append(dst)
    libiberty_a = os.path.join(work, "libiberty.a")
    for i in range(0, len(flat), 80):
        run(["ar", "rcs" if i == 0 else "rs", libiberty_a] + flat[i:i + 80])
    print("assembled", libiberty_a, os.path.getsize(libiberty_a), "bytes,", len(flat), "objects")

    # smoke link+run
    smoke = os.path.join(work, "smoke.c")
    open(smoke, "w").write(SMOKE_C)
    so = os.path.join(work, "smoke.o")
    cmd = ["gcc", "-O1", "-std=gnu99", "-DHAVE_CONFIG_H"]
    for d in inc:
        cmd += ["-I", d]
    cmd += ["-c", smoke, "-o", so]
    r = run(cmd)
    if r.returncode != 0:
        print("FAIL compile smoke")
        print(r.stderr[:3000])
        return 1
    exe = os.path.join(work, "smoke")
    r = run(["gcc", "-o", exe, so, libiberty_a])
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe])
    if r.returncode != 0 or "IBERTY SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-1500:], r.stderr[-1500:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units compile, assemble, link and run" % len(units))
    return 0


if __name__ == "__main__":
    sys.exit(main())
