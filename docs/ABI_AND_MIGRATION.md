# ABI 治理、正交目标画像与迁移状态机（ABI & Migration）

`gcpkg` 将二进制兼容性建模为一组可插拔的**类型化偏序 ABI 轴**。微内核（`lua/gcpkg/abi.lua`）只负责按确定性顺序调度当前依赖作用域内已注册的 ABI 轴并聚合诊断结果；具体的二进制格式、操作系统、架构、运行时与硬件兼容性规则全部由独立因子插件提供。

---

## 1. 正交目标画像（`binfmt × os × arch × runtime × hw`）

目标环境由五个完全正交的插件维度按需组合，复杂度呈线性增长（`O(Σ N_i)`），接入任意新 OS、CPU 架构或加速器无需修改核心或现有插件：

| 维度 | 插件目录 | 典型因子与能力 |
| --- | --- | --- |
| **二进制格式** | `plugins/binfmt/` | `elf`（32/64 位大端+小端，Linux/FreeBSD/Android 共享）、`macho`、`pe`、`wasm` —— 全部用纯 Lua 5.4 `string.unpack` 实现，零 `readelf`/`nm`/`ldd` 外部进程 |
| **操作系统** | `plugins/os/` | `linux`、`windows`、`macos`、`freebsd`、`android` —— 审计内核版本、ELF OSABI、Android API 级别（API >= 24 `DT_RUNPATH`、API >= 35 16K 页对齐）、macOS 最低版本与 Apple Silicon 签名、页大小（4K/16K/64K） |
| **CPU 架构** | `plugins/arch/` | `x86_64`、`aarch64`、`riscv64`、`ppc64le`、`ppc64`、`loongarch64`、`armv7`、`wasm32` —— 维护架构 ISA 偏序（如 `x86-64-v1..v4`、`power8..power10`），防止低 ISA 机器触发 `SIGILL` |
| **C/C++ 运行时** | `plugins/runtime/` | `glibc`、`musl`、`bionic`、`ucrt`、`msvcrt`、`freebsd-libc`、`darwin-libsystem`、`libstdc++`、`libc++`、`msvc-stl` —— 严守 **Port-First 铁律（边界 87）**：用户态运行库（`libc++`、`libstdc++`、`musl`）优先 Store 端口而非扫宿主 `/usr/lib`，提供 `[store]` + 纯轴 `[bootstrap]` 双模式破环；校验 `GLIBC_*`/`GLIBCXX_*` 向上单调兼容、禁止 `glibc`↔`musl` 与 `libstdc++`↔`libc++` 混链 |
| **硬件与加速器** | `plugins/hw/` | `cuda`、`rocm`、`vulkan`、`metal` —— 严守 **Port-First 铁律**：用户态 Loader/SDK 优先 Store 端口，仅在物理内核边界（`/proc/driver/nvidia/version`、`/sys/class/kfd`、Vulkan ICD、Metal Framework）探测硬件驱动，支持 `[abi_only]` 模式并通过 `runtime_contracts:` 延迟绑定目标机驱动 |

组合器 `plugins/profiles/compose` 在构图期按 `--target` 坐标调用各因子插件自身的 `plugin.lua` 方法生成目标画像，并将所有激活轴的 `slot_key_part(...)` 规范哈希进输入寻址 `OutputKey`——因此 `linux-x86_64-glibc-libstdc++`、`linux-x86_64-glibc-libc++`、`android-aarch64-bionic-libc++-api29`、`linux-ppc64le-pg65536` 在同一 Store 中天然隔离、永久共存。运行时兼容性按 `EffectiveRuntime = StoreRuntimeClosure ∪ TargetSysroot ∪ HostKernelBoundary` 联合判定。

---

## 2. 双端环境画像（`HostProfile` vs `ArtifactProfile`）

每次安装、原生插件加载与跨机迁移都会比对两份结构化画像：
- **`HostProfile`**：由作用域内已激活的各轴插件动态采集（Linux 直接读 `/proc/sys/kernel/osrelease`、`/etc/os-release`、`uname()`，macOS 直接读 `SystemVersion.plist`，绝不调宿主机 `uname`/`getconf`/`ldd`）。
- **`ArtifactProfile`**：安装完成后写入 `<store>/manifest/<key>.json` 的 `abi` 字段，记录各轴审计出的真实二进制事实（ELF/Mach-O/PE 架构、最大 `PT_LOAD p_align`、`DT_NEEDED`、`DT_RUNPATH`/`LC_RPATH`、`PT_INTERP`、最大 `GLIBC_*`/`GLIBCXX_*` 符号版本、`.comment` 编译器来源、Apple Silicon `LC_CODE_SIGNATURE`、硬件驱动要求等）。

---

## 3. 四级迁移决策状态机（`abi.compare_host`）

`gcpkg relocate`、`gcpkg migrate` 以及 `ctx.plugin(...)` 加载原生 `.so` 前，都会执行全轴偏序比对并给出精确决策：

| 级别 | 决策 | 触发条件与动作 |
| --- | --- | --- |
| **Level 0** | **`reuse-direct`** | 全部已注册 ABI 轴通过，且无二进制嵌入旧 Store 绝对路径、`PT_INTERP` 一致、无文本文件含旧前缀。**零修改直接复用**，保持文件哈希与代码签名完全不变。 |
| **Level 1** | **`rewrite-prefix`** | 全部二进制无需改动（已使用纯 `$ORIGIN` / `@loader_path` RPATH），仅 `.pc`/`.cmake`/`.la`/脚本/manifest 含旧前缀。仅由 `plugins/relocate/text` 执行目标平台路径风格文本重写。 |
| **Level 2** | **`patchelf` / `codesign`** | 全部 ABI 轴通过，仅需修正动态库 `RPATH`/`RUNPATH`/`PT_INTERP` 或补齐 macOS arm64 签名。由 `plugins/relocate/patchelf`（或 macOS `codesign-cli`）外科手术式修补，绝不触碰静态 ELF 与纯 `$ORIGIN` 二进制。 |
| **Level 3** | **`rebuild`** | 任一硬 ABI 不变量不满足，拒绝盲目重定位并输出结构化诊断码与修复建议（如 `E_OS_ABI_MISMATCH`、`E_ARCH_MISMATCH`、`E_ISA_INCOMPATIBLE`、`E_LIBC_MISMATCH`、`E_GLIBC_VERSION_TOO_NEW`、`E_STDLIB_MISMATCH`、`E_PAGE_SIZE_MISMATCH`、`E_ANDROID_API_TOO_NEW`、`E_MACOS_MIN_VERSION`、`E_MACOS_UNSIGNED_ARM64`、`E_CUDA_DRIVER_TOO_OLD`）。 |

---

## 4. `libc++` 与 `libstdc++` 双标准库共存

- C++ 标准库标志（如 `-stdlib=libc++`）由 `plugins/runtime/libc++` 严格注入 C++ 编译与链接步骤，绝不污染纯 C 编译。
- **`abi_surface` 精准去重**：
  - `abi_surface: c`（纯 C 接口库，如 `zlib`、`curl`、`pkgconf`）：不绑定 C++ stdlib，在 `libstdc++` 与 `libc++` 项目间共享同一 Store 槽位，零重复编译；
  - `abi_surface: cxx`（C++ 接口库，如 `abseil`、`fmt`、`llvm/*`）：严格绑定 `stdlib` 轴，同一链接闭包内禁止混链 `libstdc++` 与 `libc++`（`E_STDLIB_MISMATCH`）；
  - `exports_link_artifacts: false`（工具/CLI/可执行节点）：跨进程边界隔离，不参与消费方链接闭包约束。

---

## 5. 两道冲突门禁与 Clang-First / `gcc-only` 治理

1. **Gate 1 — 构建前图级检查**：在下载和编译前静态检测单链接闭包内的版本冲突（`E_DIAMOND_VERSION_CONFLICT`）、互斥特性冲突（`E_DIAMOND_FEATURE_CONFLICT`）、`libc`/`stdlib` 混用、ISA 越级、跨编译器静态混链（`E_COMPILER_STATIC_MIX`）以及由 `c-toolchain` 维护的跨端口链接冲突标识（`link_identity`、`soname_identity`、`exported_namespace`、`include_namespace`，例如拦截 `openssl` 与 `boringssl` 同名符号/库混链）。
2. **Gate 2 — 构建后二进制审计**：使用纯 Lua `plugins/binfmt/*` 解析真实产出文件，检查 `.comment` 编译器来源、`DT_NEEDED`、`GLIBC_*`/`GLIBCXX_*` 与段页对齐（`E_PAGE_SIZE_MISMATCH`），拦截构建脚本静默混链宿主机库的行为。

### Clang-First 与 `gcc-only` 规则

- 凡能通过干净补丁支持 Clang 静态构建的库，均采用 Clang 构建；
- 仅对真正无法用 Clang 编译的库（如 GNU Fortran 或强依赖 GCC 专有扩展）标记 `compiler_policy: gcc-only` 并节点级覆写 `@c-driver` 为 `plugins/toolchain/drivers/gcc`；
- `gcc-only` 端口默认产出共享库（`.so`），将 GCC 运行时封装在清晰动态符号边界内，供 Clang 消费方安全链接；若强行将 `gcc-only` 改为 `[static]` 并与 Clang 静态库混链，Gate 1/2 立即以 `E_COMPILER_STATIC_MIX` 拦截。
