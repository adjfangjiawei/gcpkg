#!/usr/bin/env python3
"""Direct machine proof for the libcody atomic split (task 6).

  python3 tools/verify/libcody_split_proof.py <gccsrc> <work>

Compile all 8 units -> per-unit .a -> thin assembly libcody.a ->
C++ smoke exercising MessageBuffer/Packet/Resolver/Server/Client (incl. the
in-process DirectProcess coupling and the fd-transport constructors).
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["libcody"]

CONFIG_BODY = """\
#ifndef GCPKG_SHIM_CONFIG_H
#define GCPKG_SHIM_CONFIG_H
#define HAVE_STDLIB_H 1
#define HAVE_STDIO_H 1
#define HAVE_STRING_H 1
#define HAVE_UNISTD_H 1
#define HAVE_STDINT_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_TIME_H 1
#include <stdio.h>
#include <sys/types.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <unistd.h>
#include <time.h>
#endif
"""

SMOKE_CXX = """\
#include "cody.hh"
#include <cstdio>
#include <string>
#include <utility>
#include <vector>

int main() {
  // buffer unit: integer append + lex round-trip
  Cody::Detail::MessageBuffer from;
  from.AppendInteger(7);
  std::vector<std::string> toks;
  from.Lex(toks);

  // packet unit: create + move (Destroy is protected)
  Cody::Packet p(1, 8);
  Cody::Packet q(std::move(p));

  // resolver + server + netserver(fd ctor) + client + netclient(fd ctor)
  Cody::Resolver res;
  Cody::Server srv(&res, 0, 1);
  Cody::Client cli(&srv);

  // valid HELLO handshake frame through DirectProcess (in-process mode)
  Cody::Detail::MessageBuffer din, dout;
  din.BeginLine();
  din.AppendWord("HELLO");
  din.AppendInteger(Cody::Version);
  din.AppendWord("smoke", true, 5);
  din.AppendWord("test", true, 4);
  din.EndLine();
  din.PrepareToWrite();   // terminate the frame (EndLine is a no-op; the trailing newline lands here)
  srv.DirectProcess(din, dout);

  std::vector<std::string> resp;
  dout.Lex(resp);
  if (resp.empty() || resp[0] != "HELLO") {
    fprintf(stderr, "bad response\\n");
    return 1;
  }
  printf("CODY SMOKE OK %zu %s\\n", toks.size(), resp[0].c_str());
  return 0;
}
"""


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def main():
    groot_src, work = sys.argv[1], sys.argv[2]
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    for alias in ("config.h", "gstdint.h", "cc1plugin-config.h"):
        open(os.path.join(work, alias), "w").write(CONFIG_BODY)

    inc = [work, os.path.join(groot_src, "include"), os.path.join(groot_src, "libcody")]

    unit_arcs = {}
    for name, _desc, _deps, tus in P["units"]:
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        objs = []
        for tu in tus:
            src = os.path.join(groot_src, "libcody", tu)
            obj = os.path.join(adir, tu.replace(".cc", ".o"))
            cmd = ["g++", "-c", "-O1", "-std=gnu++17", "-DHAVE_CONFIG_H",
                   "-DSRCDIR=\"libcody\""]
            for d in inc:
                cmd += ["-I", d]
            cmd += [src, "-o", obj]
            r = run(cmd)
            if r.returncode != 0:
                print("FAIL compile", name, tu)
                print(r.stderr[:2000])
                return 1
            objs.append(obj)
        arc = os.path.join(work, "libcody-%s.a" % name)
        run(["ar", "rcs", arc] + objs)
        unit_arcs[name] = arc
        print("unit", name, "(%d TU)" % len(tus))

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
    cody_a = os.path.join(work, "libcody.a")
    for i in range(0, len(flat), 80):
        run(["ar", "rcs" if i == 0 else "rs", cody_a] + flat[i:i + 80])
    print("assembled", cody_a, os.path.getsize(cody_a), "bytes,", len(flat), "objects")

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
    r = run(["g++", "-o", exe, so, cody_a])
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe])
    if r.returncode != 0 or "CODY SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-1500:], r.stderr[-1500:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units compile, assemble, link and run" % len(P["units"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
