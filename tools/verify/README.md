# tools/verify — atomization verification harness (Linux x86_64)

Real-gcc verification tooling used to validate the atomic catalog per
`docs/ATOMIC_GRANULARITY.md`. Everything here is host-neutral: it drives a
built `gcpkg` binary against the repo tree through an overlay root.

| script | purpose |
|---|---|
| `env.sh` | helper env: `ov` (overlay refresh), `newstore` (fresh store + `@c-driver` pin), `goi` (install), `fm` (formal matrix case) |
| `nmcheck.py` | store-side symbol/edge audit: dual-truth scope (cycles from `features.yaml` consume DAG; boundary edges from `atoms.yaml` atom_deps closure; duplicate strong defs leaf-vs-leaf). Usage: `nmcheck.py <store> <family>` |
| `pclink.sh` | pkg-config standalone linker (`static\|shared`); auto-selects g++ for C++ TUs |
| `skia.sh` | skia acceptance suite S1-S7 (nmcheck, MD5/Base64 KATs, aggregate static+shared, negative link, unsplit symbol reconciliation, .so variant) |
| `skia_fix.py` | skia catalog restructure + dependency (union) derivation |
| `skia_unsplit_compile.sh` | unsplit reference build (config headers first; per-file ISA flags: ml3=haswell, ml4/skx=x86-64-v4, hsw=avx2+mf16c) |
| `edgegen.py` | atom edge DAG generation/analysis |
| `tu_skia_kat.cpp` | functional KAT translation unit |
| `make_stubs.py` | regenerate the stub port tree for undeclared legacy catalog references |

## Standard family pass

1. `ov` then `newstore <family>`.
2. Build every leaf atom, `[static]` and `[shared]`, from clean stores.
3. `nmcheck.py <store> <family>` must end green (0 duplicate strong defs, 0
   cycles in the consume DAG, 0 boundary edges).
4. `pclink.sh` link checks per artifact contract; negative link case for the
   leaf-only boundary.
5. `fm` fault matrix, 9 cases (see below), all `rc=0`.
6. `gcpkg check --policy atomic` with the stub root mounted: `2056 ports,
   0 errors` current baseline.
7. Unsplit reconciliation (skia only so far): compile the upstream source set
   with `skia_unsplit_compile.sh`, `ar` the object set, and diff strong symbols
   against the atom union and the aggregate archive.

## fm 9-case matrix

All cases run `install <target> --formal-test --fault-matrix` (plus mode/
feature/json variants) with `--ports $OPORTS:<stubs>`:

1. `ports/<family>--<org>` baseline
2. same + `--all-modes`
3. same + `--all-features`
4. same + `--json`
5. `sys-ports/apt-cli`
6. `ports/curl` (regression)
7. `ports/cli11--cliutils` (regression)
8. `ports/tar--gnu` (regression)
9. `ports/nlohmann-json--nlohmann` (regression)

Expected outcome per case: `DELTA: STATUS=PASS -> PASS_FAULT_HANDLED` and
`rc=0`.

### Formal-index semantics (known, by design)

* The formal index shallow-scans `ports/` roots (depth 1): leaf atom ids
  (`ports/<family>/<unit>`) are **not** registered — `install <leaf>
  --formal-test` fails with `E_PORT_NOT_FOUND`. Matrix targets must be
  family-level (`ports/<family>--<org>`), `sys-ports/*`, or `plugins/**`.
* Plugin ports under `--formal-test` require the installed `plugin.lua` entry
  contract (`E_FORMAL_PLUGIN_ENTRY_MISSING` for `plugins/policy/atomic`) —
  engine-side plugin-port semantics, out of scope for atomization.
* `--all-modes` on a channel-bearing family correctly **FAIL**s for foreign-OS
  channel modes (explicit-mode `E_FEATURE_UNSAT` = FAIL; only feature-expansion
  branches record `SKIPPED_CONSTRAINT`). For such families the matrix substitutes
  per-mode runs (`--mode external`, `--mode binary`) for the `--all-modes` case.
* Legacy dangling catalog references are silenced by mounting the stub root
  (`make_stubs.py`); the stubs are verification scaffolding, never built.

## zig--ziglang suite

Binary-distribution family (79 atoms). `zig_catalog_fix.py` extends the
component map to a perfect partition of the official distribution (audit:
every payload file owned by exactly one atom, 0 overlap). Verification:

1. Coverage audit against the PyPI `ziglang` wheel payload (19,518 files).
2. Per-atom staging union byte-identical to the distribution tree.
3. `tu_zig_kat.zig` real builds (base64/MD5/json/zon/leb128/uri/semver/
   containers/thread) with both the stock lib and the staged-union lib.
4. `gcpkg` external-mode install + probe contract (`/usr/local/bin/zig`
   wrapper, as for pkgconf).
5. fm matrix (baseline / `--mode external` / `--mode binary` / `--all-features`
   / `--json` + 5 cross-family regressions).
6. `check --policy atomic` clean.

## gcc--gnu suite (in progress)

Source-tree family (150 components). `gcc_catalog_fix.py` extends the
component map to the runtimes (libgo/libdruntime/libphobos/libgrust-*/
libgcobol/libgm2-*/libga68/...), the 51 CPU + 14 OS machine-description
groups, and the support units (gcc-ginclude/gcc-doc/gcc-po/dist-build-infra/
dist-meta), with `non_atomized` recording testsuites/contrib/maintainer-scripts
(G4 required-lines policy) mirrored into `source.exclude_paths`. Verification:

1. Coverage audit (`dist_partition_audit.py` semantics): non-excluded tree
   21,965 files = 20,918 owned + 1,047 flat compiler-proper files pending the
   skia-style SCC split; 0 overlaps, 0 orphans.
2. Real builds (host gcc): libgcobol autotools full build (quadmath +
   libxml2 2.14.5), libga68.a (53 exported syms), libsanitizer_backtrace.a,
   libiberty/libdecnumber/libbacktrace (earlier milestone) + cplus_demangle KAT.
   Documented boundaries: libgm2* prefixed registration bodies require a gm2
   bootstrap; full-tree configure requires gmp/mpfr/mpc headers.
3. gcpkg source-mode installs (sha-verified codeload fetch).
4. fm matrix: baseline / --all-features (368 scenarios) / --json / --mode
   external / --mode source (+ 5 cross-family regressions).
5. `check --policy atomic` clean (2178 ports baseline).

## Stage-0 deps

`gcpkg` itself is built with system cmake/ninja against a pinned deps prefix:
lua 5.4.8 (static + `lua5.4.pc`), yaml-cpp 0.8.0 (shared), pkgconf 2.3.0
(`pkg-config` symlink). `/usr/local/bin/pkg-config` and `pkgconf` are wrapper
scripts pointing into the prefix — gcpkg forbids `PATH` entries outside the
store (`E_OUTSIDE_STORE_ACCESS_FORBIDDEN`), wrappers must stay in `/usr/local/bin`.
