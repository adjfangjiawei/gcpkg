# gcpkg Engineering Audit, Adversarial Negative-Impact & Formal Verification Standard

> **Status**: Mandatory persistent engineering standard for all future architecture reviews, microkernel edits, plugin changes, and port refactoring in `gcpkg`.

---

## 1. Core Discipline (Zero Shortcuts, Zero Fake Code)

0. **Mandatory Pre-Work Standard Reading**: Before starting EVERY audit, review, or refactor work session, you MUST read this entire standard document (`docs/ENGINEERING_AUDIT_STANDARD.md`) from line 1 to the final line first.
1. **Simultaneous Tri-Source Reading**: Every code audit MUST read **three sources together**:
   - The full concatenated probed source code + directory trees;
   - The architecture specification / design plan;
   - The acceptance checklist.
   Never judge a rule from a single file, a grep snippet, or an assumption.
2. **No Partial File Reads for ANY File (Mandatory 100% Whole-File Reading)**: **NEVER read ANY file partially — regardless of file type** (source code, Lua/C++/Python scripts, `features.yaml`, JSON, Markdown docs, plans, checklists, logs, scratch bundles, or command output files). Whenever you open or inspect ANY file, you MUST read **100% of that entire file from line 1 to its final line** (if a single read is truncated by tool line/byte limits, you MUST immediately continue reading consecutive ranges/offsets until every single line and byte of the file has been read). Skipping sections, using `head`/`tail`/`[:N]` slices, sampling, or reasoning from grep snippets alone is strictly forbidden.
3. **Mandatory Concatenation (`cat`) for Multiple `< 1000`-Line Files**: Whenever an audit/task involves more than one file and includes files with `< 1000` lines, you MUST first concatenate (`cat`) all those files into a single consolidated bundle file (via the per-rule probe script) and read 100% of that single bundle file instead of opening small files piecemeal (only when there is strictly a single `< 1000`-line file in total may it be read directly).
4. **Fix-All-In-Sight Rule**: When a probe surfaces code for Rule $R_k$, you MUST fix:
   - Rule $R_k$'s own defects;
   - Any downstream rules' defects visible in the same code;
   - Any sloppy, non-contract, batch-stamped, or fake code discovered in the same pass.
5. **Absolute Honesty, Anti-Forgery & Zero Static Data in `.lua`**:
   - NEVER fabricate SHA-256 digests, fake `OK\n` / `|| true` examples, empty no-op `use.lua` stubs, numbered bucket directories (`*-1`, `*-2`, `*-misc`, `*-other`), or silent `post_install fs.rm` sibling-pruning monoliths.
   - **Zero Static Values in `.lua` (Mandatory Data/Behavior Separation)**: `.lua` files (`build.lua`, `plugin.lua`, `use.lua`, `run.lua`, `_common.lua`) MUST contain ONLY behavior/logic and MUST NEVER hardcode static values — no hardcoded dependency port IDs (e.g., `ctx.dep("ports/7zip--ip7zip")`), no hardcoded binary name lists, no hardcoded URLs/versions/SHA-256s, no hardcoded source-file tables, no hardcoded quotas/priorities/OS-package names. ALL static configuration and metadata MUST live in `.yaml` files (`features.yaml`, `facts.yaml`, `platform_macros.yaml`, `atoms.yaml`, etc.) or dedicated patch/source files, and `.lua` reads them dynamically via `ctx.doc` / `manifest` / `yaml.parse(...)`.
   - NEVER claim an E2E or runtime guarantee is verified unless the actual compiled binary or test suite executed and passed it.
6. **Anti-Rubber-Stamp / Adversarial Test Skepticism**:
   - If a test suite or formal verification run passes 100% immediately / without uncovering real defects during initial validation of complex ports or subsystems, **treat that immediate green result as a critical red flag** for a validation bug, silent fallback (`declarative_fallback`), dead assertion, or test cheating.
   - You MUST audit the validator and test assertions themselves line-by-line AND prove with adversarial negative cases that broken code genuinely FAILS before trusting any `PASS` result.

---

## 2. Mandatory Iterative Probe → Audit → Fix → Re-Probe Loop ($\ge 5$ Cycles)

Every major audit or refactor campaign MUST execute at least **5 closed cycles**:

1. **Write Dedicated Per-Rule Probe Scripts**:
   - Each probe script discovers ALL potentially relevant files **and full directory structures** (to catch fake/orphan/leaked directories).
   - Concatenate (`cat`) the full directory tree, automated anomaly pre-scan, and full target source files into a single consolidated bundle for unbroken reading.
   - Always include a repository-wide **Duplicate & Fake-Code Probe** (exact SHA-256 duplicates, comment-stripped duplicates, template skeletons, banned sandbox globals, empty/IIFE stubs, leaked `.gcpkg/` dirs).
2. **Audit Against Plan & Checklist**: Record every concrete bug with exact `file:line` evidence.
3. **Apply Surgical Fixes + Executable Regression Tests**:
   - Every fixed microkernel or contract bug MUST get a dedicated automated test assertion in `tests/test_microkernel_contracts.lua` or `tests/test_safety_and_audit.lua`.
4. **Re-Probe & Syntax/Gate Check**:
   - Re-run the probe script to prove the defect count dropped to `0`.
   - Run `luac5.4 -p` over every modified Lua file.
   - Run ALL repository CI gates (`tests/test_host_isolation_audit.py`, `tests/test_atomic_granularity_audit.py`, `tests/test_port_acceptance_audit.py`, `tests/test_negative_impact_gate.py`).
5. **Live Binary Verification (Final Cycle)**:
   - Compile the C++20 microkernel cleanly in an out-of-tree build directory (e.g. `/tmp/gcpkg-build`, never polluting the repo).
   - Verify `ldd` links ZERO banned domain libraries (`libcurl`, `libarchive`, `libssl`, `libcrypto`).
   - Run live microkernel tests against the compiled binary (all 5 frozen §9.4 `canonical_encode_v1` SHA-256 vectors, empty-store smoke tests, symlink-safe `rm`, empty-`PATH` enforcement, `parallel_dag` self-loop rejection).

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
  --store /tmp/gcpkg-formal-empty \
  --preset standard \
  --if "os=linux,arch=x86_64,libc=musl,stdlib=libc++,@http=plugins/acquire/curl-http" \
  --discover-all \
  --fault-matrix \
  --sim-remote "remote-gpu-cuda:os=linux,arch=x86_64,libc=glibc,max_glibc=2.38,stdlib=libstdc++,max_glibcxx=3.4.32,nvidia_driver=550.54.14" \
  <target-ports-or---all-ports>
```

Architectural rules enforced on every reachable `(port, counterfactual_env, mode, feature, fault)` branch:
0. **Strict Microkernel Purity Inside Formal Verification (Red Line 1)**: Formal verification (`lua/gcpkg/formal.lua`, `lua/gcpkg/sim_env.lua`, C++20 guards) MUST NEVER violate the microkernel architecture — ZERO hardcoded domain vocabulary (no C/C++/CMake/pkg-config/Autotools env var names like `CPATH`/`LIBRARY_PATH`/`CMAKE_PREFIX_PATH`/`PKG_CONFIG_PATH`, no hardcoded OS/compiler/domain rules inside microkernel Lua). ALL domain-specific formal policies, forbidden env-var lists, ABI checks, and behavioral assertions MUST be supplied by installed plugins / `.yaml` data files through generic microkernel hooks!
1. **Hard Kernel + C++20 Zero-Side-Effect Guard**: ANY port or plugin that fails to short-circuit and attempts to spawn a real OS process, write a real OS file, or `dlopen` a native `.so` during `--formal-test` is IMMEDIATELY aborted at the C++/kernel boundary (`E_FORMAL_REAL_PROCESS_FORBIDDEN` / `E_FORMAL_REAL_FS_WRITE_FORBIDDEN` / `E_FORMAL_NATIVE_PLUGIN_FORBIDDEN` / Linux `SIGSYS`).
2. **Pure Single-File Full-Path Executable Allowlist (`E_UNREGISTERED_EXECUTABLE`, ALWAYS ON)**: Even outside `--formal-test`, C++20 `Process.cpp` enforces a permanent, un-disableable single-file full-path whitelist (`registerAllowedExecutable` rejects bare names, wildcards, and directories — plugins and system ports are strictly forbidden from registering entire directories like `/usr/bin`). Attempting to execute any unregistered command (e.g. `ls`, `/bin/ls`, `/usr/bin/env /bin/ls`) immediately prints `FATAL [E_UNREGISTERED_EXECUTABLE]` and calls `std::abort()` (uncatchable by Lua `pcall`).
3. **In-Memory Table Lookup + Structured Intent Recording (`IntentLedger`)**: ALL external interactions (virtual FS, virtual process exec, virtual HTTP/registry fetch, virtual OS pkg DB, virtual C/C++ stdlib ABI state `libstdc++`/`libc++`/`msvc-stl`, virtual GPU/CUDA hardware, virtual multi-remote SSH/store transfers) degrade strictly into in-memory table lookup + canonical `IntentLedger` recording (`ctx.intent`).
4. **Per-Port Topological Formal Installation & Deep Behavioral Simulation (`formal_install` + `formal_verify`)**: Every plugin and port in the planned DAG is formally installed in topological order via its own `build.lua` `formal_install(ctx)` and real `use.lua` (`consume()` & `activate()`, verifying zero `E_ENV_CONFLICT` and zero dev-var leak in `activate()`), AND every plugin's real `plugin.lua` is instantiated against a sealed Virtual Scope (`sim_env.lua`) and exercised across comprehensive normal & adversarial simulated scenarios (path traversal, symlink escape, zip-bomb quotas, corrupt inputs, missing binaries, version drift, OS/arch/ABI mismatches, host-package protection) via `formal_verify(ctx)` so real implementation bugs are caught BEFORE any real host installation!
5. **Full Option Auto-Discovery & 10-Fault Chaos Matrix**: `--discover-all` enumerates all `when:` facts, external environment toggles, multi-candidate `@capability` providers, `modes:`, and `features:`; `--fault-matrix` injects `remote_crash`, `power_loss`, `network_down`, `host_pkg_drifted`, `host_pkg_protected`, `content_tamper`, `lease_held`, `plugin_crash`, `cpp_stdlib_drift`, and `gpu_driver_missing`, verifying fail-closed `E_*` handling and post-fault store integrity.
6. **Mandatory Plugin-by-Plugin Formal-Install Verification (`gcpkg install --formal-test`), Source-Code-Driven Functional-Point Atomization (`ports/curl` / `ports/curl/rand` Bar) & Manual Step-by-Step Review**:
   - EVERY test run and EVERY acceptance verification (`AC-*`) MUST run `gcpkg install --formal-test` (plus `uninstall`/`run`/`gc`/`verify` `--formal-test` checks where applicable) **plugin-by-plugin (one plugin at a time)** across the active `plugins/` tree (plus directly modified active ports such as the `ports/curl` exemplar), **strictly NEVER referencing or reading quarantined legacy ports in `_trash/`**.
   - **Functional-Point Atomization Floor (`ports/curl` & `ports/curl/rand` Exemplar — Guided by Functional Cohesion, NOT an Arbitrary File Count)**: Whenever any software port is authored or rebuilt in `ports/` or `sys-ports/`, **every single cohesive functional point MUST be its own independent atomic port** — directly modeled after `ports/curl` (e.g., `ports/curl/rand` = `lib/rand.c` for cryptographic PRNG, `ports/curl/parsedate` = `lib/parsedate.c`, `ports/curl/speedcheck`, `ports/curl/cookie`, `ports/curl/vauth-sigv4`, `ports/curl/proto-mqtt`, `ports/curl/vtls`). **Do NOT fixate on an arbitrary absolute file count (such as "at most 5 files per atom")**: a real functional point naturally contains however many tightly coupled source files belong to that single feature (1 file for a focused utility like `rand`, or more files when an indivisible functional unit genuinely spans multiple closely coupled files); conversely, never artificially split one cohesive functional point into fake `*-1`/`*-2` slices just to satisfy a file count, and never lump unrelated functional points together even if they only total 2–3 files. Coarse module/library buckets, numbered fake buckets (`*-1`/`*-2`), catch-all `*-misc`/`core` dumps, or upstream monolith build targets (`./configure`, root `CMakeLists.txt`, `//base:base`, `//:skia`, `//:v8_monolith`) are **strictly forbidden**.
   - **Mandatory Source-Code-Driven Decomposition (ZERO Guesswork)**: The exact atom list, `extract_paths`, `#include` / symbol dependency edges, L0 `platform_macros.yaml` facts, vendored-3rd-party exclusions, and source-level decoupling patches of EVERY atomized port MUST be derived by **fetching and analyzing the actual pinned upstream source code** — never guessed from memory or stamped from generic templates. For ultra-large trees (e.g., `chromium`, which at `ports/curl/rand` functional-point granularity can decompose into tens to hundreds of thousands of real atoms), decomposition MUST follow real upstream source analysis rather than superficial fake wrappers.
   - **Mandatory Manual Inspection of Every Formal-Install Step (No Blind Automation)**: Keep `lua/gcpkg/formal.lua` domain-pure (do NOT fake atomicity checks via shallow heuristics). Instead, you MUST **carefully inspect every single step, dependency node, build behavior, and recorded intent** emitted by `gcpkg <cmd> --formal-test` for each plugin/port tested. If ANY package anywhere in the formal-install closure is observed to be broken, unatomized, or below the `ports/curl` functional-point atomization bar, you MUST strictly judge the test **FAILED**, fix it cleanly from real source code, and re-verify until every single step passes.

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
gcpkg install --formal-test --store /tmp/gcpkg-formal-empty --if "os=linux,arch=x86_64,libc=musl,stdlib=libc++" --fault-matrix <plugin-by-plugin & modified active ports>
```

After all 9 gates exit `0`, commit cleanly with a concise summary and push immediately to all configured remotes (`origin` and `github`).
