# gcpkg ABI, Compatibility, Multi-Variant Coexistence & Migration Architecture

> **Four North-Star Guarantees**: **Compatibility** · **Determinism** · **Selectability** · **Clarity**

`gcpkg` is a microkernel package and workspace manager. Instead of blindly running
`patchelf` across machines or overwriting shared store slots when two projects need
different ABIs or options, `gcpkg` models **compatibility as a typed partial order**
over explicit environment facts, dependency coupling rings, and input-addressed store slots.

---

## 1. Dual Environment Profiles (`HostProfile` vs `ArtifactProfile`)

Every build and every migration compares two structured JSON profiles:

### 1.1 `HostProfile` (dynamic axis-driven collection via `lua/gcpkg/abi.lua` & plugin ports)
`lua/gcpkg/abi.lua` stays completely domain-agnostic and delegates concrete environment dimensions to plugin ports registered via `abi.register_axis(name, spec)` (such as `core-ports/plugins/c-toolchain/` and `ports/nvidia/plugin.lua`):
- **OS & Kernel**: `os`, `arch`, `kernel_version`, `page_size` (e.g. `4096`, `16384`, `65536`)
- **libc**: `libc` (`glibc` | `musl` | `ucrt` | `darwin`), `libc_version` (numeric tuple, e.g. `2.39`), `interp` (e.g. `/lib64/ld-linux-x86-64.so.2` or `/lib/ld-musl-x86_64.so.1`)
- **C++ Runtime**: host `libstdc++` max `GLIBCXX_3.4.xx` / `CXXABI_1.3.xx`, availability of `libc++`
- **CPU ISA**: `cpu_level` (`x86-64-v1`..`x86-64-v4`, `armv8.0`..`armv9.0`) + exact feature flag set (`avx`, `avx2`, `fma`, `avx512f`, `sve`, …)
- **NUMA & System Runtime**: `numa_nodes`, `has_libnuma`, `libnuma_soname`
- **GPU / Proprietary Drivers (slow axis, auto-activated for Ring-3 artifacts)**: `nvidia` (`driver_version`, `driver_max_cuda`, `gpu_sms`, `has_libcuda` registered by `ports/nvidia/plugin.lua`), plus any custom hardware/NPU/ROCm axis registered by third-party ports.

### 1.2 `ArtifactProfile` (recorded in every `manifest.json` after install)
- `abi`: effective `{ os, arch, libc, libc_target_version, cxx_stdlib, cxx11_abi, cpu_level, cpu_flags, isa_mode, gpu_sm, numa, backend }`
- `abi_surface`: `"c"` | `"cxx"` | `"header"` | `"tool"`
- `compat_ring`: `0` (store-hermetic) | `1` (base libc) | `2` (system hardware lib) | `3` (kernel/driver/proprietary), paired with `driver_binding: "hard" | "dlopen-stub"`
- `build_deps` / `runtime_deps` & `native_plugin`: compile-only deps stay excluded from runtime migrations; `native_plugin.path` is automatically rewritten during `relocate`/`migrate`
- `elf_audit` / `binary_audit`: real binary scan from platform plugin (e.g. `core-ports/platforms/linux/elf.lua`), recording `elf_count`, `static_only`, `interps`, `needed`, `rpaths`, `has_old_store_rpath`, `max_glibc`, `max_glibcxx`, `max_cxxabi`, `isa_levels`, `has_nv_fatbin`, `cxx_runtimes_linked`

---

## 2. Four-Ring Dependency Coupling Model

| Ring | Name | Examples | Portability & Migration Rule |
|---|---|---|---|
| **Ring 0** | Store-Hermetic | `libz.a`, `libssl.so`, headers, pure-store libs | Portable across compatible ABI; prefer `$ORIGIN` RPATH |
| **Ring 1** | Base OS / libc | `libc.so.6`, `libm.so.6`, `libpthread.so.0`, `ld-musl-*.so.1` | `glibc`: **upward-only** (`artifact.max_glibc <= target.glibc`); `musl` ↔ `glibc`: **hard incompatible** |
| **Ring 2** | System / Hardware Runtime | `libnuma.so.1`, `libibverbs.so.1`, `libasound.so.2`, `libdrm.so.2` | Requires matching SONAME & host capability; missing/mismatch -> **rebuild** |
| **Ring 3** | Kernel / Driver / Proprietary | `libcuda.so.1`, `libcudart.so.*`, `libnvidia-ml.so.1`, `libdcgm.so.*`, `libamdhip64.so` | Never naively `patchelf` across driver/GPU mismatch; check driver max CUDA + GPU SM SASS/PTX; mismatch -> **mandatory rebuild** (`dlopen-stub` ports explicitly mark `driver_binding = "dlopen-stub"`) |

---

## 3. Four-Tier Migration Decision Lattice (`abi.compare_host`)

Replacing one-size-fits-all `patchelf`, `gcpkg migrate` / `gcpkg relocate` (and `gcpkg.plugins.check_abi` before `dlopen`ing native `.so` plugins) evaluates every package through a strict 4-tier lattice. Whenever any package or native plugin in scope has `compat_ring >= 3`, slow hardware/driver axes are automatically probed before making the decision:

1. **`reuse-direct` (Level 0 — zero binary modification)**
   - All ABI / libc / C++ stdlib / CPU ISA / NUMA / Ring 2–3 invariants hold, AND no ELF embeds `old_store` in `RPATH`/`RUNPATH`, AND `PT_INTERP` matches target (or ELF is static), AND no text files contain `old_store`.
   - **`patchelf` is NOT invoked** — preserves binary hashes, Go pclntab, and signatures.
2. **`rewrite-prefix` (Level 1 — text metadata only)**
   - All binary invariants hold and ELFs need zero patching; only `.pc`, `.cmake`, `.la`, or shebang scripts contain `old_store`.
3. **`patchelf` (Level 2 — surgical ELF path fix ONLY after ABI proof)**
   - Every ABI/version/ISA/driver check passed, AND at least one dynamic ELF has `old_store` in `RPATH`/`RUNPATH` or needs `PT_INTERP` updated.
   - Static ELFs and `$ORIGIN`-only ELFs are **never** touched.
4. **`rebuild` (Level 3 — mandatory source recompilation)**
   - Triggered with explicit structured reasons whenever ANY hard invariant fails:
     - `E_OS_ARCH_MISMATCH`: OS or CPU architecture differs
     - `E_LIBC_MISMATCH`: `glibc` ↔ `musl` boundary crossed
     - `E_GLIBC_VERSION_TOO_NEW`: `artifact.max_glibc > target.libc_version` (numeric tuple compare)
     - `E_CXX_STDLIB_MISMATCH`: `libc++` ↔ `libstdc++` or `cxx11_abi` mismatch on a `cxx` surface
     - `E_GLIBCXX_TOO_NEW`: `artifact.max_glibcxx > target.max_glibcxx`
     - `E_ISA_INCOMPATIBLE`: `artifact.cpu_level > target.cpu_level` or missing required ISA flag (prevents silent `SIGILL`)
     - `E_PAGE_SIZE_MISMATCH`: page-size sensitive binary across incompatible kernel page sizes
     - `E_NUMA_INCOMPATIBLE`: hard `libnuma` dependency on a target lacking matching `libnuma`
     - `E_DRIVER_ABI_MISMATCH` / `E_CUDA_SM_MISMATCH`: Ring 3 kernel/driver/CUDA mismatch

---

## 4. `libc` (`glibc` / `musl` / `zig`) & `C++ stdlib` (`libc++` / `libstdc++`)

### 4.1 `libc` Governance & Zig Hermetic Cross-libc
- Projects declare their desired ABI cleanly in `gcpkg.yaml`:
  ```yaml
  abi:
    libc: glibc          # glibc | musl
    libc_version: "2.28" # optional glibc floor (realized via `zig cc -target ...-gnu.2.28`)
    cxx_stdlib: libc++   # libstdc++ | libc++
    cxx11_abi: 1         # 1 (default) | 0 (legacy libstdc++ ABI)
    isa: x86-64-v2       # baseline | x86-64-v2 | x86-64-v3 | x86-64-v4 | native
    backend: clang       # clang (default) | zig
  ```
- **Zig backend (`backend: zig` or explicit `libc_version` floor)**: drives `zig cc` / `zig c++` with `-target <arch>-linux-gnu.<ver>` or `-target <arch>-linux-musl`, enabling deterministic glibc-2.17/2.28 or static-musl builds on any modern host without legacy containers.
- **Hard Boundary**: `glibc` and `musl` CANNOT coexist inside the same link closure (`E_LIBC_CONFLICT`), while build-time tools (`abi_surface: "tool"`) cross only a process boundary and stay cleanly isolated.

### 4.2 Dual-End C++ Standard Library Support (`libc++` + `libstdc++`)
- `-stdlib=libc++` / `-stdlib=libstdc++` is injected strictly into `CXXFLAGS` and C++ link steps — **never** into `CFLAGS`.
- `abi_surface` governs propagation and deduplication:
  - **`c`**: pure C exports with zero C++ stdlib linkage -> **shared across `libc++` and `libstdc++` projects** (zero redundant rebuilds!).
  - **`cxx`**: C++ exports -> **strictly bound** to `(cxx_stdlib, cxx11_abi)`; every C++ edge in a link closure must match (`E_CXX_STDLIB_CONFLICT`).
  - **`header`**: header-only (inherits consumer's C++ stdlib at compile time).
  - **`tool`**: standalone executable (process boundary, isolated from consumer ABI).
- Ports whose upstream hardcodes `-lstdc++` or assumes GCC internals carry minimal port-local patches so they build cleanly under **both** `libc++` and `libstdc++`, or explicitly declare `stdlib_support: ["libstdc++"]` so conflicts fail fast before compilation.

---

## 5. Multi-Version / Multi-Config Coexistence & Hash Locking

### 5.1 Collision-Free Store Slots
In the shared global store (`$GCPKG_STORE`), slot keys follow:
- **Default host ABI + default options**: `<flat_id>-<version>` (clean and cache-compatible with standard builds).
- **Any non-default ABI, feature set, version, patch, option, or variant dep**:
  `<flat_id>-<version>-<abi_short>-<hash12>`
  where `<abi_short>` encodes effective ABI axes (omitting `cxx_stdlib` for `abi_surface: "c"` ports so C libraries deduplicate cleanly across `libc++`/`libstdc++`!), and `<hash12>` hashes all build-affecting inputs + direct dependency slot keys.

### 5.2 Per-Project `gcpkg.lock` (Schema 2)
Each project maintains its own `gcpkg.yaml` and `gcpkg.lock`. Multiple projects sharing one
`$GCPKG_STORE` independently resolve and lock their exact DAG:
- `abi_profile`: project's normalized ABI tuple
- `host_profile`: summary of the build host facts
- `resolved[]`: per-package `{ name, version, key (exact store slot), abi_surface, compat_ring, abi, features, options, source, deps (exact dep slot keys), fingerprint, artifact_sha256 }`
- `--frozen-lockfile`: verifies that current resolution matches `gcpkg.lock` identically before building.

---

## 6. Two-Gate Conflict Detection & Actionable Diagnostics

1. **Gate 1 — Pre-Build Graph Solver (`compat.check_graph`)**: detects `E_LIBC_CONFLICT`, `E_CXX_STDLIB_CONFLICT`, `E_DIAMOND_VERSION_CONFLICT`, `E_ISA_INCOMPATIBLE`, `E_GLIBC_TOO_NEW`, `E_STDLIB_UNSUPPORTED`, `E_DRIVER_ABI_MISMATCH` before downloading or compiling a single file.
2. **Gate 2 — Post-Build ELF Closure Verifier (`compat.verify_artifact`)**: inspects actual installed ELFs and static archives (`llvm-readelf` / `llvm-nm` / Lua ELF64 reader) to catch rogue upstream build scripts that silently linked host `libc.so.6` during a `musl` build or `libstdc++.so.6` during a `libc++` build.

Every diagnostic emits: **Error Code**, **Offending Package**, **Exact Dependency Path**, **Root Cause**, and **Concrete Fix Hints**.

---

## 7. Clang-First Policy & GCC-Only Cross-Compiler ABI Governance

`gcpkg` treats **Clang + lld** as its first-class default toolchain across all ports and projects, while cleanly supporting upstream libraries that strictly require **GCC** (e.g., GNU Fortran, GCC-only extensions/builtins, or legacy GNU-only inline assembly):

0. **Patch-for-Clang-First Policy (Non-Negotiable)**: Any library that *can* be built statically with Clang via a clean upstream patch (fixing GCC-only flags, warning-as-error, or minor C/C++ idioms) **MUST be patched to support Clang static builds** instead of being marked `gcc-only`. `compiler_policy = "gcc-only"` is strictly a last-resort escape hatch for genuinely unpatchable GCC-only codebases.
1. **Declarative Policy**: Ports that genuinely cannot compile with Clang declare `compiler_policy = "gcc-only"` (or `requires_gcc = true` / `supported_compilers = { "gcc" }`) in `build.lua` or `features.yaml`.
2. **Automatic Shared-Library Default (`.so`)**: Any `gcc-only` port automatically defaults to **`shared` (`.so`)** linkage instead of `static` (`.a`). The `.so` encapsulates GCC's own runtime dependencies (`libgcc_s.so.1`, `libgfortran.so`, `libquadmath.so`, `libgomp.so`, etc.) behind a clean ELF dynamic symbol boundary, allowing Clang executables and Clang static libraries to link cleanly against it (including `libc++` consumers when `abi_surface = "c"`).
3. **Hard Guard Against Mixed-Compiler Static Linking (`E_COMPILER_STATIC_MIX`)**:
   - Mixing a GCC-only `.a` static archive with Clang `.a` static archives (or linking a GCC-only `.a` directly into a Clang project or port) risks incompatible LTO bitcode (GIMPLE vs LLVM IR), mismatched compiler builtins (`libgcc` vs `compiler-rt`), OpenMP runtime clashes (`libgomp` vs `libomp`), and C++ ABI/EH-frame issues.
   - **Gate 1 (`compat.check_graph`)** runs before compilation/linking in **both projects (`project.lua`) and ports (`port.lua`)**. If a `gcc-only` port is explicitly forced to `[static]` and combined with any Clang static library (or a Clang consumer), `gcpkg` fails immediately with `E_COMPILER_STATIC_MIX`, naming the offending GCC-only static port, the conflicting Clang static libraries/consumer, the exact dependency path, and concrete fix hints (keep `[shared]` default or unify on GCC).
   - **Gate 2 (`elf.lua` + `compat.verify_artifact`)** inspects `.comment` sections (`readelf -p .comment`) on installed ELFs and `.a` archives to detect real binary compiler provenance (`gcc` vs `clang`) and catch silent static fallbacks (`W_GCC_ONLY_EXPECTED_SHARED`) or mixed-compiler objects inside a single archive (`E_COMPILER_STATIC_MIX`).
   - A `gcc-only` port with `abi_surface = "cxx"` implicitly restricts `stdlib_support = { "libstdc++" }` and is rejected under `abi.cxx_stdlib: libc++` (`E_STDLIB_UNSUPPORTED`) even when built as `.so`.

