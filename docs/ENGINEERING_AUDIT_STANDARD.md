# gcpkg Engineering Audit, Adversarial Negative-Impact & Formal Verification Standard

> **Status**: Mandatory persistent engineering standard for all future architecture reviews, microkernel edits, plugin changes, and port refactoring in `gcpkg`.

---

## 1. Core Discipline (Zero Shortcuts, Zero Fake Code)

1. **Simultaneous Tri-Source Reading**: Every code audit MUST read **three sources together**:
   - The full concatenated probed source code + directory trees;
   - The architecture specification / design plan;
   - The acceptance checklist.
   Never judge a rule from a single file, a grep snippet, or an assumption.
2. **Fix-All-In-Sight Rule**: When a probe surfaces code for Rule $R_k$, you MUST fix:
   - Rule $R_k$'s own defects;
   - Any downstream rules' defects visible in the same code;
   - Any sloppy, non-contract, batch-stamped, or fake code discovered in the same pass.
3. **Absolute Honesty & Anti-Forgery**:
   - NEVER fabricate SHA-256 digests, fake `OK\n` / `|| true` examples, empty no-op `use.lua` stubs, numbered bucket directories (`*-1`, `*-2`, `*-misc`, `*-other`), or silent `post_install fs.rm` sibling-pruning monoliths.
   - NEVER claim an E2E or runtime guarantee is verified unless the actual compiled binary or test suite executed and passed it.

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

## 5. Mandatory Zero-Real-Install Formal Installation, Virtual Local/Remote Simulation & Chaos Verification (`gcpkg formal-test`)

Immediately after negative-impact convergence, execute **zero-real-install formal installation & chaos testing** using `gcpkg`'s built-in `formal-test` command, backed by **OS kernel child-process bans** (Linux Seccomp-BPF `SECCOMP_MODE_FILTER` + Windows JobObject `ActiveProcessLimit=1` + C++20 `std::abort()` on any real process spawn, native `.so` load, or real disk mutation) and the **Virtual Local & Remote Environment Simulator (`lua/gcpkg/sim_env.lua`)**:

```bash
gcpkg formal-test \
  --store /tmp/gcpkg-formal-empty \
  --preset standard \
  --if "os=linux,arch=x86_64,libc=musl,stdlib=libc++,@http=plugins/acquire/curl-http" \
  --discover-all \
  --fault-matrix \
  --sim-remote "remote-gpu-cuda:os=linux,arch=x86_64,libc=glibc,max_glibc=2.38,stdlib=libstdc++,max_glibcxx=3.4.32,nvidia_driver=550.54.14" \
  <target-ports-or---all-ports>
```

Architectural rules enforced on every reachable `(port, counterfactual_env, mode, feature, fault)` branch:
1. **Hard Kernel + C++20 Zero-Side-Effect Guard**: ANY port or plugin that fails to short-circuit and attempts to spawn a real OS process, write a real OS file, or `dlopen` a native `.so` during `formal-test` is IMMEDIATELY aborted at the C++/kernel boundary (`E_FORMAL_REAL_PROCESS_FORBIDDEN` / `E_FORMAL_REAL_FS_WRITE_FORBIDDEN` / `E_FORMAL_NATIVE_PLUGIN_FORBIDDEN` / Linux `SIGSYS`).
2. **Pure Single-File Full-Path Executable Allowlist (`E_UNREGISTERED_EXECUTABLE`, ALWAYS ON)**: Even outside `formal-test`, C++20 `Process.cpp` enforces a permanent, un-disableable single-file full-path whitelist (`registerAllowedExecutable` rejects bare names, wildcards, and directories — plugins and system ports are strictly forbidden from registering entire directories like `/usr/bin`). Attempting to execute any unregistered command (e.g. `ls`, `/bin/ls`, `/usr/bin/env /bin/ls`) immediately prints `FATAL [E_UNREGISTERED_EXECUTABLE]` and calls `std::abort()` (uncatchable by Lua `pcall`).
3. **In-Memory Table Lookup + Structured Intent Recording (`IntentLedger`)**: ALL external interactions (virtual FS, virtual process exec, virtual HTTP/registry fetch, virtual OS pkg DB, virtual C/C++ stdlib ABI state `libstdc++`/`libc++`/`msvc-stl`, virtual GPU/CUDA hardware, virtual multi-remote SSH/store transfers) degrade strictly into in-memory table lookup + canonical `IntentLedger` recording (`ctx.intent`).
4. **Per-Port Topological Formal Installation**: Every plugin and port in the planned DAG is formally installed in topological order via its own `build.lua` `formal_install(ctx)` and real `use.lua` (`consume()` & `activate()`, verifying zero `E_ENV_CONFLICT` and zero dev-var leak in `activate()`).
5. **Full Option Auto-Discovery & 10-Fault Chaos Matrix**: `--discover-all` enumerates all `when:` facts, external environment toggles, multi-candidate `@capability` providers, `modes:`, and `features:`; `--fault-matrix` injects `remote_crash`, `power_loss`, `network_down`, `host_pkg_drifted`, `host_pkg_protected`, `content_tamper`, `lease_held`, `plugin_crash`, `cpp_stdlib_drift`, and `gpu_driver_missing`, verifying fail-closed `E_*` handling and post-fault store integrity.

Any reachable branch failing `gcpkg formal-test` MUST be fixed and re-run until convergence (`failed == 0`, `REAL_FILES == 0`).

---

## 6. Mandatory Pre-Commit & Release Gate Command

Every commit touching `Source/`, `lua/`, `plugins/`, `ports/`, or `sys-ports/` MUST pass ALL 9 gates with exit code `0`:

```bash
python tests/test_host_isolation_audit.py
python tests/test_atomic_granularity_audit.py
python tests/test_port_acceptance_audit.py
python tests/test_negative_impact_gate.py
python tests/test_formal_no_exec_gate.py
python tests/formal_proofs/prove_all_boundaries.py
lua5.4 tests/test_microkernel_contracts.lua
lua5.4 tests/test_safety_and_audit.lua
gcpkg formal-test --store /tmp/gcpkg-formal-empty --if "os=linux,arch=x86_64,libc=musl,stdlib=libc++" --fault-matrix <modified-ports>
```

After all 9 gates exit `0`, commit cleanly with a concise summary and push immediately to all configured remotes (`origin` and `github`).
