# gcpkg Engineering Audit, Adversarial Negative-Impact & Formal Verification Standard

> **Status**: Mandatory persistent engineering handbook for ALL architecture reviews, microkernel edits, plugin changes, port authoring/refactoring, and acceptance campaigns in `gcpkg`.
> **Rule #0**: Read this ENTIRE document from line 1 to the final line before starting every work session.

---

## 0. Top-Priority Iron Laws (最高铁律 — 每次动手前必须遵守)

> [!IMPORTANT]
> **以下 6 条是最高优先级工作纪律。违反任意一条即视为工作流程不合格，必须立刻返工。**

1. **先大面积全量扫库 → 一次拿全上下文 → 深度思考 → 一次完成修改（严禁“看一点改一点”）**:
   - **禁止碎片化试错**: 严禁只看一两个文件就匆忙改一行、跑一次报错、再看一点再改一点。这种“看一点改一点”的模式极其低效且极度浪费时间。
   - **正确节奏（少操作、多思考、一次到位）**:
     1. **全量扫库拿全上下文 (`先全量扫库再动手`)**: 在写或改任何代码之前，必须先对**整个仓库**做大面积全量扫描——覆盖全部目录（`Source/`、`lua/`、`plugins/`、`ports/`、`sys-ports/`、`docs/`、`tests/`，以及 `_trash/` 仅作历史库用法与避坑参考、严禁在活测试中引用）和所有核心 brain 文档（尤其是最高参考 `architecture_refactor_plan.md` 与 `acceptance_checklist.md`），一次性把所有相关的代码文件、配置、上游源码与历史坑点全部收集并读完。
     2. **深度思考所有细节与边界**: 拿全上下文后先停下来深度思考——把整条调用链、数据流、边界条件、依赖传递、平台差异、负向影响、并发与安全约束全部推演清楚，一次性列出完整问题清单与联动方案。
     3. **一次性批量精准修改**: 想透全部细节后，再一次性完成所有关联修改，然后做完整验证，绝不挤牙膏式反复试错。
2. **最高参考权威 (`architecture_refactor_plan.md`)**:
   - `<brain>/architecture_refactor_plan.md` 是整个项目架构、6 条红线、7 大机制、87 条边界、§8.11/§8.12 契约与模型、原子化与多模式标准的**最高权威参考**，优先级高于其它一切文档；任何设计或验收决策必须反复全文对照该文件。
3. **100% 整文件阅读 + 小文件必须 `cat` 合并阅读**:
   - **任何文件永不得只看一部分**（无论 `.cpp`/`.h`/`.lua`/`.yaml`/`.py`/`.json`/`.md`/日志/输出文件）：打开即必须从第 1 行读到最后 1 行；遇到工具截断必须立刻连续读完剩余区间。
   - 涉及多个 `< 1000` 行文件时，必须先用探查脚本一次性 `cat` 合并到一个 bundle 文件再整份通读，严禁零碎逐个点开。
4. **绝对禁止越权内嵌第三方库、严禁乱放第三方依赖 & 严守代码行级功能点原子尺度（[ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md)）**:
   - **第三方唯一归属且绝不乱放**: 不属于本 Port 的第三方库（如 `xxhash`、`libb2`、`libdivsufsort`、`zlib`、`zstd`、`openssl`、`grpc`、`cpp-httplib`）**只能放在它唯一应该归属的顶级 `ports/<lib>--<org>`**，严禁在消费方 Port 内编译 vendored 源码或私设包装子包；并且第三方依赖边**只能挂在代码行中真正 `#include`/调用它的精确功能原子上**，严禁乱挂到不引用它的原子（如 `zstd/hist` 绝不挂 `xxhash`）、L0 `config`/`headers` 或其他 Port！
   - **代码行级双向功能点尺度 + ≥500 行真实软件 Example（防过粗 + 防过碎！）**: 必须严格遵守 [ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md) 的 G1–G6 硬判据——**具体原子化的标准必须以每一行库的具体代码实现的功能为准，绝对不能以模块为单位或以文件名称作为标准**（既严禁粗暴模块合桶或单文件多独立功能不拆解，也**严禁机械切碎成没有独立语义、单个节点无法单独使用的碎渣**）；每个保留的独立原子必须做好可用解耦 Patch，并**亲手逐个编写**一个 **≥500 行真正干活、功能绝不雷同、真正解决实际问题的独立软件 Example**（严禁批量生成/占位/复制粘贴），同时在 `features.yaml` 声明 `examples:` 功能说明以供 `gcpkg examples <功能>` 检索；若某原子实在无独立软用，绝不硬凑 example，果断干掉/归并，确不可干掉者须写明 `no_example_reason`。
5. **`.lua` 零静态值铁律 (`Data / Behavior Separation`) & 微内核纯净 (`Red Line 1`)**:
   - 所有 port/plugin 的 `.lua`（`build.lua`/`plugin.lua`/`use.lua`/`run.lua`/`_common.lua`）只允许包含行为逻辑，**严禁硬编码任何静态值**（依赖 ID、二进制名、URL/版本/SHA-256、源文件列表、配额、OS 包名等必须全部放在 `.yaml` 或独立补丁/源码文件中）。
   - 微内核（`Source/` 与 `lua/gcpkg/*.lua`，包括 `formal.lua`/`sim_env.lua`）严禁出现任何领域词汇、具体编译器/构建系统/环境变量硬编码。
6. **实事求是 + 原子高效 (`< 3s/atom`) + 反橡皮图章 (`Anti-Rubber-Stamp`)**:
   - 严禁伪造摘要/日志/测试结果、严禁空壳 `use.lua` 或假编号桶（`*-1`/`*-2`/`*-misc`）、严禁在活测试中引用 `_trash/`。
   - 小原子 port 实装效率必须高（单原子安装目标 `< 3s`），绝不容忍低效串行或重型无谓 CMake 胶水开销；必须开启内置 `--trace` 实时监控每步耗时与进程树 `%CPU`，CPU 占用极低时严禁盲等，必须立即定位并消灭瓶颈。
   - 如果复杂子系统/port 初次验证就瞬间 100% 全绿而未暴露任何真实缺陷，必须立刻将其视为**验证器存在盲区或测试作弊的红色警报**，逐行审计断言并用负向对抗用例证明坏代码确实会失败。
7. **唯一双目录铁律 (`ONLY gcpkgstore & gcpkgtest`)、非系统安装零越界写入 & C++20 外部目录硬拦截**:
   - **全部测试目录、C++ 构建目录与 Store 目录仅允许位于以下两个位置**：
     - `F:\SoftwareDevelop\gcpkg\gcpkgstore`（`/mnt/f/SoftwareDevelop/gcpkg/gcpkgstore`）
     - `F:\SoftwareDevelop\gcpkg\gcpkgtest`（`/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest`）
   - **绝对禁止**将任何 Store、测试、编译目录、临时文件或缓存放置在 WSL 内部文件系统（`/tmp`、`/var/tmp`、`/root`、`/home` 或任何非 `/mnt/f` 目录）。
   - **`gcpkg` 非系统安装方式（`scope == "store"`）安装的任何内容与子进程临时目录（`TMPDIR`/`TEMP`/`TMP`/`HOME`/`XDG_*`）永远不得写入任何非 `--store` 指定目录**。
   - **C++20 外部目录访问硬拦截与永久黑名单**：
     - 除非显式声明允许目录，否则任何访问 `--store` 之外目录的操作必须立即报错并硬崩溃（`FATAL [E_OUTSIDE_STORE_ACCESS_FORBIDDEN]` + `std::abort()`）；
     - **`/tmp`、`/var/tmp`、`/root/.cache` 永久禁止访问且永远无法申请权限**（`FATAL [E_FORBIDDEN_HOST_DIR]` + `std::abort()`）；
     - 申请 `--store` 之外权限仅允许**常规系统安装目录**，且每次申请必须打印明确的 `[HOST-DIR-ACCESS]` 警告日志（标明具体 Port、系统目录、读写动作与 `LOW`/`MEDIUM`/`HIGH`/`CRITICAL` 风险等级）。

---

## 1. Core Audit Discipline (Tri-Source Reading & Fix-All-In-Sight)

1. **Simultaneous Tri-Source Reading**: Every code audit MUST read **three sources together** in full:
   - The full concatenated probed source code + full directory trees;
   - The architecture specification (`architecture_refactor_plan.md`);
   - The acceptance checklist (`acceptance_checklist.md`).
   Never judge a rule from a single file, a grep snippet, or an assumption.
2. **Fix-All-In-Sight Rule**: When a full-context scan surfaces code for Rule $R_k$, fix in the same pass:
   - Rule $R_k$'s own defects;
   - Any downstream rules' defects visible in the same code;
   - Any sloppy, non-contract, batch-stamped, or fake code discovered in the same pass.
3. **Executable Truth Only**: NEVER claim an E2E, timing, or runtime guarantee is verified unless the actual compiled binary or test suite executed and proved it with real observed output.

---

## 2. Mandatory Iterative Probe → Audit → Fix → Re-Probe Loop ($\ge 5$ Cycles)

Every major audit or refactor campaign MUST execute at least **5 closed cycles**:

1. **Write Dedicated Per-Rule Probe Scripts**:
   - Discover ALL potentially relevant files **and full directory structures** across the entire repository (catching fake/orphan/leaked directories).
   - Concatenate (`cat`) the full directory tree, automated anomaly pre-scan, and full target source files into a single consolidated bundle for unbroken reading.
   - Always include a repository-wide **Duplicate & Fake-Code Probe** (exact SHA-256 duplicates, comment-stripped duplicates, template skeletons, banned sandbox globals, empty/IIFE stubs, leaked `.gcpkg/` dirs).
2. **Audit Against Plan & Checklist**: Record every concrete bug with exact `file:line` evidence.
3. **Apply One-Shot Surgical Fixes + Executable Regression Tests**:
   - After thinking through all root causes and side effects, apply all fixes together and add dedicated automated regression assertions in `tests/test_microkernel_contracts.lua` or `tests/test_safety_and_audit.lua`.
4. **Re-Probe & Syntax/Gate Check**:
   - Re-run the probe script to prove the defect count dropped to `0`.
   - Run `luac5.4 -p` over every modified Lua file.
   - Run ALL repository CI gates (`tests/test_host_isolation_audit.py`, `tests/test_atomic_granularity_audit.py`, `tests/test_port_acceptance_audit.py`, `tests/test_negative_impact_gate.py`).
5. **Live Binary Verification (Final Cycle)**:
   - Compile the C++20 microkernel cleanly in an out-of-tree build directory strictly under `F:\SoftwareDevelop\gcpkg\gcpkgtest\build` (`/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build`, NEVER in `/tmp` or inside the repo).
   - Verify `ldd` links ZERO banned domain libraries (`libcurl`, `libarchive`, `libssl`, `libcrypto`).
   - Run live microkernel tests against the compiled binary (all 5 frozen §9.4 `canonical_encode_v1` SHA-256 vectors, empty-store smoke tests, symlink-safe `rm`, empty-`PATH` enforcement, `parallel_dag` self-loop rejection, real cold-store installs under `F:\SoftwareDevelop\gcpkg\gcpkgtest\`).

---

## 3. Mandatory Formal Boundary Proofs

After all $\ge 5$ audit cycles pass, boundary conditions MUST be formalized and mechanically checked in [`tests/formal_proofs/prove_all_boundaries.py`](../tests/formal_proofs/prove_all_boundaries.py):

- **Pillar 1**: Microkernel minimality, `VisibilityClosure ⊆ InstallationClosure`, permission lattice monotonicity (`Req ∩ Pol ∩ Grant`, `Iso=max`, `Lim=min`), zero delegation privilege amplification, symlink-safe unlink non-interference.
- **Pillar 2**: `canonical_encode_v1` prefix-free injectivity + 5 frozen §9.4 vectors, multi-output sibling acyclicity (`DFS ≡ Kahn`), post-convergence `PlanNodeId → OutputKey` DAG re-verification necessity, `ImmutableOutputRef` anti-conflict decision table completeness.
- **Pillar 3**: 5-closure projection algebra (`Runtime`, `Development`, `Deploy`, `Retention`, `Inspection`) non-leakage & build-time materialized `consume → runtime` soundness.
- **Pillar 4**: Kleene 3-valued logic information-monotonicity (`eval_when_3val`), conditional mutually-exclusive `CandidateGraph` DAG resolution, Stage-0 pruning soundness via `ArtifactNode`, live repository bootstrap subgraph acyclicity.
- **Pillar 5**: Two-phase commit/uninstall crash-interleaving visibility safety, linearized `AcquireLease` vs `Retire` zero-TOCTOU race-freedom, exhaustive $2^8 = 256$-state Boundary #79 5-gate host uninstall safety proof (`REMOVE ⇔ ∧_{i=1}^8 G_i`).
- **Pillar 6**: `GCPKG_CTRL_V1 <nonce>` control/data plane non-forgeability, HTTP registry true-ancestor path containment, live repository structural invariants (`CMakeLists.txt` purity, 75/75 §9.3 error codes, 0 fake buckets).

---

## 4. Mandatory Change Inventory, Positive/Negative Impact Analysis & Convergence Loop

Before declaring ANY engineering campaign finished, you MUST:

1. **Publish a Complete Change Inventory** listing every modified subsystem, file, and commit SHA.
2. **Formally Classify Provably Positive Fixes**: State the exact mathematical theorem, live binary proof, or CI gate demonstrating why each fix strictly improves soundness/safety without breaking valid behavior.
3. **Explicitly Declare Potential Negative Impacts / Regression Risks**:
   - For EVERY behavioral tightening (e.g., `VisibilityClosure` isolation, empty-`PATH` removal, stricter digest checks, `load_local` refactors, directory renames, API rewrites, `--strict-*` flags), write down the exact failure mode it could cause in existing ports, plugins, or workflows.
4. **Write & Run an Adversarial Negative-Impact Probe Script** ([`tests/test_negative_impact_gate.py`](../tests/test_negative_impact_gate.py)):
   - Mechanically scan the entire repository for EVERY declared potential negative impact (`N-01` .. `N-k`).
5. **Fix Until Convergence (`0` Real Negative Findings)**:
   - Every real regression or broken call site surfaced by the negative-impact probe MUST be fixed immediately, followed by re-running the negative-impact probe, all unit/audit suites, and the formal proof suite until `TOTAL FINDINGS == 0`.

---

## 5. Mandatory Zero-Real-Side-Effect Formal Verification (`gcpkg <cmd> --formal-test`)

Immediately after negative-impact convergence, execute **zero-real-side-effect formal verification & chaos testing** using `gcpkg`'s universal `--formal-test` flag on real commands (`gcpkg install --formal-test ...`, `gcpkg run --formal-test ...`, `gcpkg uninstall --formal-test ...`, `gcpkg gc --formal-test`, `gcpkg verify --formal-test`, or any plugin command), backed by **OS kernel child-process bans** (Linux Seccomp-BPF `SECCOMP_MODE_FILTER` + Windows JobObject `ActiveProcessLimit=1` + C++20 `std::abort()` on any real process spawn, native `.so` load, or real disk mutation) and the **Virtual Local & Remote Environment Simulator (`lua/gcpkg/sim_env.lua`)**:

```bash
gcpkg install --formal-test \
  --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty \
  --preset standard \
  --if "os=linux,arch=x86_64,libc=musl,stdlib=libc++,@http=plugins/acquire/curl-http" \
  --discover-all \
  --fault-matrix \
  --sim-remote "remote-gpu-cuda:os=linux,arch=x86_64,libc=glibc,max_glibc=2.38,stdlib=libstdc++,max_glibcxx=3.4.32,nvidia_driver=550.54.14" \
  <target-ports-or---all-ports>
```

Architectural rules enforced on every reachable `(port, counterfactual_env, mode, feature, fault)` branch:

0. **Strict Microkernel Purity Inside Formal Verification (Red Line 1)**: Formal verification (`lua/gcpkg/formal.lua`, `lua/gcpkg/sim_env.lua`, C++20 guards) MUST NEVER violate the microkernel architecture — ZERO hardcoded domain vocabulary (no C/C++/CMake/pkg-config/Autotools env var names, no hardcoded OS/compiler/domain rules inside microkernel Lua). ALL domain-specific formal policies, forbidden env-var lists, ABI checks, and behavioral assertions MUST be supplied by installed plugins / `.yaml` data files through generic microkernel hooks.
1. **Hard Kernel + C++20 Zero-Side-Effect Guard**: ANY port or plugin that fails to short-circuit and attempts to spawn a real OS process, write a real OS file, or `dlopen` a native `.so` during `--formal-test` is IMMEDIATELY aborted at the C++/kernel boundary (`E_FORMAL_REAL_PROCESS_FORBIDDEN` / `E_FORMAL_REAL_FS_WRITE_FORBIDDEN` / `E_FORMAL_NATIVE_PLUGIN_FORBIDDEN` / Linux `SIGSYS`).
2. **Pure Single-File Full-Path Executable Allowlist (`E_UNREGISTERED_EXECUTABLE`, ALWAYS ON)**: Even outside `--formal-test`, C++20 `Process.cpp` enforces a permanent, un-disableable single-file full-path whitelist (`registerAllowedExecutable` rejects bare names, wildcards, and directories — plugins and system ports are strictly forbidden from registering entire directories like `/usr/bin`). Attempting to execute any unregistered command (e.g. `ls`, `/bin/ls`, `/usr/bin/env /bin/ls`) immediately prints `FATAL [E_UNREGISTERED_EXECUTABLE]` and calls `std::abort()` (uncatchable by Lua `pcall`).
3. **In-Memory Table Lookup + Structured Intent Recording (`IntentLedger`)**: ALL external interactions (virtual FS, virtual process exec, virtual HTTP/registry fetch, virtual OS pkg DB, virtual C/C++ stdlib ABI state `libstdc++`/`libc++`/`msvc-stl`, virtual GPU/CUDA hardware, virtual multi-remote SSH/store transfers) degrade strictly into in-memory table lookup + canonical `IntentLedger` recording (`ctx.intent`).
4. **Per-Port Topological Formal Installation & Deep Behavioral Simulation (`formal_install` + `formal_verify`)**: Every plugin and port in the planned DAG is formally installed in topological order via its own `build.lua` `formal_install(ctx)` and real `use.lua` (`consume()` & `activate()`, verifying zero `E_ENV_CONFLICT` and zero dev-var leak in `activate()`), AND every plugin's real `plugin.lua` is instantiated against a sealed Virtual Scope (`sim_env.lua`) and exercised across comprehensive normal & adversarial simulated scenarios via `formal_verify(ctx)` so real implementation bugs are caught BEFORE any real host installation.
5. **Full Option Auto-Discovery & 10-Fault Chaos Matrix**: `--discover-all` enumerates all `when:` facts, external environment toggles, multi-candidate `@capability` providers, `modes:`, and `features:`; `--fault-matrix` injects `remote_crash`, `power_loss`, `network_down`, `host_pkg_drifted`, `host_pkg_protected`, `content_tamper`, `lease_held`, `plugin_crash`, `cpp_stdlib_drift`, and `gpu_driver_missing`, verifying fail-closed `E_*` handling and post-fault store integrity.
6. **Plugin-by-Plugin Formal-Install Verification, Source-Code-Driven Functional-Point Atomization (`ports/curl` / `ports/curl/rand` Bar) & Manual Step-by-Step Review**:
   - EVERY test run and EVERY acceptance verification (`AC-*`) MUST run `gcpkg install --formal-test` (plus `uninstall`/`run`/`gc`/`verify` `--formal-test` checks where applicable) **plugin-by-plugin (one plugin at a time)** across the active `plugins/` tree (plus directly modified active ports), **strictly NEVER referencing quarantined legacy ports in `_trash/`**.
   - **Line-Level Functional-Point Atomization Floor ([docs/ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md))**: Atomization MUST be governed by **the exact functionality implemented by every line of library code** — NEVER by upstream modules/directories and NEVER mechanically by filenames! Every indivisible functional point MUST be its own independent atomic port (e.g., `zstd/hist`, `zstd/ddict`, `zstd/huf-decompress`, `bzip2/blocksort`, `curl/rand`), including splitting multi-function single files via §7.0.4 declarative patches (`xxhash.c`, `patchelf.cc`, `zstd_compress.c`, `bzlib.c`). NEVER bundle multiple distinct concepts into coarse module buckets (`entropy`, `decompress`, `tables`, `containers`, `legacy-v01-v04`). Derive 100% conserved code coverage, exact `extract_paths`, `#include`/symbol edges, rendered L0 `config.h`, `when:` arch/OS guards, vendored-3rd-party exclusions, exact minimal third-party dep placement (zero misplaced deps), and decoupling patches strictly from reading the **actual pinned upstream source code**, and PROVE every family with a **real `gcpkg install` compilation & API/CLI test**.
   - **Mandatory Manual Inspection of Every Formal-Install Step (No Blind Automation)**: Carefully inspect every step, dependency node, build behavior, and recorded intent emitted by `gcpkg <cmd> --formal-test`. If ANY package anywhere in the closure is broken, coarsely bucketed, has misplaced third-party dependencies, or violates [docs/ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md), strictly judge the test **FAILED**, fix it from real source code, and re-verify until every single step passes.

Any reachable branch failing `gcpkg <cmd> --formal-test` MUST be fixed and re-run until convergence (`failed == 0`, `REAL_FILES == 0`).

---

## 6. Mandatory Pre-Commit & Release Gate Command

Every commit touching `Source/`, `lua/`, `plugins/`, `ports/`, or `sys-ports/` MUST pass ALL 9 gates with exit code `0` (with Gate 9 verifying active `plugins/` one-by-one plus any modified active ports, NEVER touching `_trash/`):

```bash
python tests/test_host_isolation_audit.py
python tests/test_atomic_granularity_audit.py
python tests/test_port_acceptance_audit.py
python tests/test_negative_impact_gate.py
python tests/test_formal_no_exec_gate.py
python tests/formal_proofs/prove_all_boundaries.py
lua5.4 tests/test_microkernel_contracts.lua
lua5.4 tests/test_safety_and_audit.lua
gcpkg install --formal-test --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty --if "os=linux,arch=x86_64,libc=musl,stdlib=libc++" --fault-matrix <plugin-by-plugin & modified active ports>
```

After all 9 gates exit `0`, commit cleanly with a concise summary and push immediately to all configured remotes (`origin` and `github`).

---

## 7. Code Deduplication & Anti-Boilerplate Long-Term Governance (长期代码去重治理规范)

Code deduplication is a **permanent, continuous engineering objective** across `Source/`, `lua/gcpkg/`, `plugins/`, `ports/`, and `sys-ports/` — every refactor and every newly authored port/plugin MUST actively minimize duplicated logic while **strictly obeying `architecture_refactor_plan.md`**:

### 7.1 Mandatory Reuse Layers (严禁重复造轮子)
1. **Domain-Pure Microkernel Helpers (`lua/gcpkg/util.lua`, `lua/gcpkg/fs.lua`)**:
   - Reuse `util.prepend`, `util.merge_into`, `util.make_env_helper`, `util.uniq`, `util.merge`, `util.concat`, `fs.move_tree_contents` instead of re-implementing local prepend/merge/env/tree-move loops.
2. **Atomic Port Family Execution Toolbox (`plugins/recipe/atomic.lua`)**:
   - All atomic C/C++ port families (outside Stage-1 bootstrap ports that intentionally avoid `plugins/recipe` cycles) MUST delegate `headers`, `atom`, `assemble`, `cli`, and `meta` build + `formal_install` pipelines to `plugins/recipe/atomic.lua` (`build_headers`/`formal_headers`, `build_atom`/`formal_atom`, `build_assembled_lib`/`formal_assembled_lib`, `build_cli`/`formal_cli`, `build_meta`/`formal_meta`, `export_lib_metadata`, `formal_abi_for`, `lookup_by_os`, `patch_file_anchors`), keeping each family's `_common.lua` concise (~60–110 lines) and 100% behavior-only (all data in `platform_macros.yaml` / `atoms.yaml`).
3. **Shared OS-Channel Skeletons (`plugins/channels/external/plugin.lua`)**:
   - All OS/external channel plugins MUST reuse `resolve_cli_tool`, `make_liveness_check`, `make_probe_binding`, `run_os_pkg_install`, `run_os_pkg_uninstall`, and `make_rpm_helpers` rather than duplicating host-lock, provenance-snapshot, or Boundary #79 5-gate uninstall state machines.
4. **Category & Family `_common.lua` (`load_local("../_common.lua")`)**:
   - Verbatim-identical `build.lua` files within a plugin category (`plugins/<cat>/*`) or `sys-ports/*` MUST share a sibling `_common.lua` via `return load_local("../_common.lua")` (strictly inside `family_dir` per gate `N-02`).

### 7.2 Four Non-Negotiable Plan Guardrails (去重绝不可触碰的架构底线)
1. **Red Line 1 (Microkernel Purity)**: NEVER move domain vocabulary (OS/arch/libc/stdlib/compiler/env-var/channel names) into `Source/` or `lua/gcpkg/*.lua` just to save lines; domain helpers belong in `plugins/`.
2. **Red Line 2 & AC-093 (Installed `use.lua` Self-Containment)**: Installed `<store>/pkg/<key>/share/gcpkg/use.lua` MUST remain 100% self-contained without `--ports`. NEVER call `load_local(...)` inside `use.lua`; deduplicate `use.lua` strictly via `require("gcpkg.util")` (`util.prepend`, `util.merge_into`).
3. **Tier 0 `plugins/arch/*` Independence**: Every `plugins/arch/*/plugin.lua` MUST keep `deps: []` and remain self-contained (zero central arch runtime interpreter). Only build-time `plugins/arch/_common.lua` may be shared.
4. **Boundary #76 & Zero-Static-Data-in-Lua**: NEVER collapse ports into inert YAML-only stubs without active `build.lua` + `use.lua`, and NEVER introduce hardcoded static values into shared Lua helpers.

### 7.3 Continuous Measurement
Before every major merge/wave completion, measure and track:
- Exact duplicate line ratio across `*.lua` (excluding generated test fixtures and `_trash/`),
- Cross-file 12-line sliding-window clones across `_common.lua` and `plugin.lua`,
- Ensuring every new port wave adds near-zero Lua boilerplate duplication by reusing `plugins/recipe/atomic.lua` and `sys-ports/_common.lua`.
