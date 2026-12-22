# gcc flat-root split plan (compiler proper, 1,047 files)

Analysis state after `flat_cluster.py` (tools/verify) on the codeload
gcc-mirror tree `releases/gcc-16.2.0`:

* 524 `.cc` + 401 `.h` + 41 extensionless (ChangeLogs, helper scripts) + 32
  `.def` + 50 misc (`.awk`/`.in`/`.py`/`.opt`/…)
* local `#include` graph: 9,400 edges, **0 mutual-include SCCs** (DAG) — the
  split may follow file-level functional units without include-cycles forcing
  merges
* prefix-family census (top): `tree*` 79, `gimple*` 73, `tree-ssa*` 68,
  `gen*` 37, `ipa*` 23, `omp*` 15, `lto*` 14, `rtl*` 14, `value*` 14,
  `lra*` 10, `dwarf2*` 9, `ira*` 9, `optabs*` 9, `selftest*` 9, `graphite*` 8,
  `range*` 7, `df*` 6, `sel-sched*` 6, `loop*` 6, …

## Assignment skeleton (G2 one-concept units; G5 merges noted)

1. **`gcc-gen-*`** — the 37 `gen*` machine-description generators, one atom
   per generator tool (`genemit`, `genopinit`, `genattr`, …) — each produces a
   distinct generated artifact (`insn-emit.cc`, `insn-opinit.cc`, …).
2. **`gcc-tree-ir`** — core tree/gimple IR machinery: `tree*.cc` non-pass
   units (`tree.cc`, `tree-eh`, `tree-cfg`, `tree-into-ssa`, `tree-outof-ssa`,
   `gimple*.cc` iterator/predicates/pretty-print basics). To be audited
   file-by-file for pass leakage (G3 patches if a file mixes IR + pass code).
3. **One atom per optimization pass** where a pass is a self-contained
   concept: `tree-vrp*` (value-range propagation), `tree-ssa-ccp*`,
   `tree-ssa-dse*`, `tree-ssa-sink*`, `tree-ssa-forwprop*`, `tree-stdarg*`,
   `tree-switch-conversion*`, `tree-parloops*`, `tree-vectorizer*` (vect
   family — G5 merge of `tree-vectorizer.{cc,h}` + cost/params helpers),
   `tree-predcom*`, `tree-if-conv*`, `tree-loop-*`, `gimple-fold` …
4. **`gcc-ipa-*`** — one atom per IPA pass (`ipa-cp`, `ipa-sra`, `ipa-icf`,
   `ipa-modref`, `ipa-pure-const`, `ipa-inline`+`ipa-fnsummary` (G5 merge:
   inline is unusable without its summaries), `ipa-prop`, `ipa-fnsummary`).
5. **`gcc-rtl-core`** + **`gcc-rtl-passes`** — emit-rtl/recog/rtlanal/simplify
   core vs scheduling/reload/cse/gcse/bypass/reorg passes (each pass a
   candidate atom: `gcc-pass-cse`, `gcc-pass-gcse`, `gcc-pass-sched`,
   `gcc-pass-reload`, …).
6. **`gcc-alloc`** — register allocation family: `ira*`, `lra*`, `regrename`,
   `regcprop`, `caller-save`, `reload` support (G5: ira+lra are one
   alloc-engine concept? **open cohesion question** — L50 review needed).
7. **`gcc-lto-*`** — lto + lto-streamer family (14 files) — one atom (G5:
   streamer is meaningless alone) unless the audit shows clean boundaries.
8. **`gcc-dwarf2`**, **`gcc-coverage`** (gcov*), **`gcc-profile`**,
   **`gcc-predict`**, **`gcc-sanitizers`** (asan/tsan/ubsan/lsan/hwasan/sancov
   pass glue — G5 merge candidates), **`gcc-graphite`**, **`gcc-omp`** (OpenMP
   pass+libfunc family), **`gcc-selftest`** (9 files — verification scaffold,
   `non_atomized` candidate per the run_self_test ban? **open question**:
   selftests are compile-time gated test hooks inside the compiler).
9. **`gcc-options`** — `opt*`/`opts*`/`params*`/`options.*`/`toplev` glue —
   the driver-adjacent configuration machinery (G5 merge).
10. **`gcc-collect2`**, **`gcc-cpp`-adjacent glue** (`attribs`, `mkdeps`,
    `file-prefix-map`, `pretty-print`, `diagnostic*`, `dumpfile`, `json*`,
    `spellcheck*`, `hash-table`, `vec`, `sbitmap`, `bitmap`, `alloc-pool`,
    `obstack`, `fibonacci`, `splay-tree`, `et-forest`, `hashtab` — utility
    family → **`gcc-support-libs`** per G5, or per-concept where already
    standalone (wide-int, real, hash-table).

## Verification bar (once assigned)

* `facts.yaml` `components` entries with **explicit file lists** (dir walk
  rules out; every one of the 1,047 files appears in exactly one atom)
* coverage audit: 0 uncovered / 0 overlap for the flat root
* extract+stage through gcpkg source mode; real compiles of the compilable
  units (config.h-shimmed units; full insn-generated units require a
  configured tree — documented boundary like libgm2/gmp)
* fm matrix + `check --policy atomic`

## Open cohesion questions (L50 review queue)

* ira+lra single alloc-engine atom vs two
* selftest family: atom vs `non_atomized`
* `gen*` per-tool atoms vs `gcc-gen` family atom (37 tools each independently
  runnable = per-tool G2-true; G5 says avoid 37 micro-nodes — decide at review)
* collect2 (4 files + its own linker concept) — own atom vs support family

---

## Phase 2 结果（2026-12-22，gcc_flat_fix.py）

**1,047/1,047 全归属，0 未归，OVERLAP 0**（审计见下方终值）。

- **173 新原子**落地（facts.yaml 150→323 组件）：38 个 gen 生成器逐工具原子 + gcc-gen-support 内核（gensupport/genattr-common/read-md/conditions.h）；gcc-build-infra（含 genmultilib、configure 脚本）；gcc-gen-pass-instances（awk）；gcc-options（opts 全家 + .opt/.awk/.py/.urls）；gcc-driver；IR 核心（tree-ir/gimple-ir/gimplify/fold/ssa/cgraph）；**25 个 pass 原子**（ccp/dse/dce/sink/forwprop/fwprop/phiopt/pre/reassoc/sccvn/tailmerge/threadjump/uninit/strlen/alias/pta/math-opts/store-merging/strength-reduction/warn/paths/propagate/crc/hardening/bitint/array-bounds/isel/stdarg/coroutine/assume/call-cdce/emutls/dom/value-prof/tracer/trans-mem/parloops…）；loop 优化族（35 文件）；tree-vect（17 文件）；vrp（33 文件）；ipa 族 11 原子；RTL 核心 + 22 个 RTL pass 原子；df/ira/lra 分立；lto-streamer；builtins/optabs/expr/function/predict/varasm/dwarf2/coverage/omp/graphite；~50 个支撑容器原子（bitmap/vec/hash/wide-int/graph/pretty-print/json/xml…）；selftest（15 文件、ENABLE_CHECKING 门控）；diagnostics 扩展 38 文件并入现有 gcc-diagnostics 组件；rtl-ssa.h 并入 gcc-rtl-ssa。

**归属规则（可复现）**：显式清单（子串/前缀精确）→ 同名兄弟 stem 归位 → 残余显式表 → 未归即中止（无兜底桶，符合 G2）。生成器 = `tools/verify/gcc_flat_fix.py`（`--audit` 出全量分组）。

**终值审计**：expanded owned 24,789 / **OVERLAP 0** / **flat-root 1,047 uncovered 0**。

**注意**：多核 canon 过滤在核太少时静默漏过滤——执行侧需分批核（"1" 与批量 2 核混跑）；单点核=非批量。
