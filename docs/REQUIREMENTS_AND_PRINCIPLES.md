# gcpkg 架构原则与工程规范

> 本文档定义 `gcpkg` 的核心架构边界、原子化 Port 设计规范、编译器与 ABI 兼容治理模型、4 级迁移机制、远程构建范式及生态路线图，面向所有开发者与 Port 贡献者。

---

## 1. 产品定位与微内核边界

1. **定位**：`gcpkg` 是面向 AI Agent 与开发者的**无头 IDE / 原子化元包管理器**（`0BSD` 协议），统一管理 C/C++ 库、多语言工具链、构建系统插件、硬件 SDK 以及桌面/CLI 应用软件。
2. **纯净微内核（严禁在内核写死构建工具或安装渠道个数）**：
   - C++ 本体（`Source/Core/`）仅保留最小自举三件套（`libarchive`、`libcurl`、`EVP_sha256`）与进程/文件系统/Lua 宿主能力。
   - 全部微内核扩展插件独立维护在与 `ports/` 齐平的专用端口目录 `core-ports/` 下（与 `ports/` 共享统一命名空间、可自由互相引用），彻底避免插件目录与软件本体混杂：
     - **构建系统插件（`core-ports/systems/<name>/`）**：全部构建系统适配器——含冷启动自举根（`systems/cc`、`systems/make`、`systems/autotools`、`systems/external`，默认 `system` 模式）及高层构建系统（`systems/cmake`、`systems/meson`、`systems/gn`、`systems/cargo`、`systems/zig`、`systems/go`、`systems/npm`、`systems/python`、`systems/cabal`、`systems/dune`、`systems/dub`、`systems/fpm`、`systems/asdf` 等）——一律通过 [core-ports/systems/build-systems.yaml](../core-ports/systems/build-systems.yaml) 与 `lua/gcpkg/build_rules.lua` 声明注册与动态调度，`lua/gcpkg/build/` 仅保留薄转发代理。
     - **安装渠道插件（`core-ports/channels/<name>/`）**：`lua/gcpkg/backends.lua` 仅保留 5 个最小自举原语（`native`、`url`、`git`、`local`、`call`）；所有 OS 包管理器渠道（`apt`、`dnf`、`pacman`、`apk`、`zypper`、`nix`、`brew`、`macports`、`winget`、`scoop`、`choco`、`pkg`、`flatpak`、`snap`）及外部生态渠道（`pkgconfig`、`vcpkg`、`conan`、`github`、`system` 等）一律通过 [core-ports/channels/install-channels.yaml](../core-ports/channels/install-channels.yaml) 与 `lua/gcpkg/channels.lua` 动态加载，内核中零硬编码渠道表。
     - **目标平台 Triplet 插件（`core-ports/triplets/<name>/`）**：每个目标平台/ABI Triplet 作为独立插件端口实现（`native`、`x64-linux-clang`、`x64-linux-musl-clang` 等），`lua/gcpkg/triplet.lua` 仅保留通用插件加载与动态转发。
     - **组合元包（`core-ports/suites/<name>/`）**：将工具本体（`ports/`）与规则插件（`core-ports/systems/`）按需聚合成易用套件。
   - **CLI 参数严禁写死或限死具体构建系统与安装渠道枚举**：命令行只定义通用参数槽位（如 `--system=<name>`、`--cmd=<command>`、`<channel>:<pkg>`），不校验或限制具体构建工具/渠道名称；一切可选值均由当前生效注册表（`ports/` 与项目本地 `gcpkg-ports/`）的 `build-systems.yaml` / `install-channels.yaml` 动态注册，并通过 `gcpkg systems` / `gcpkg channels` / `gcpkg backends` 运行时发现。
3. **多种安装渠道与多构建方式选择（严禁后续 Port 遗忘）**：
   - 任何库、工具或应用 Port 在合理场景下应通过 `features.yaml` 支持多种构建方式与多种安装渠道的互斥切换，例如：`cmake` / `cc`（直接源码无 CMake 编译）/ `binary`（预编译二进制）/ `system`（自动探测宿主机 OS 渠道）/ `apt` / `dnf` / `brew` / `winget` / `scoop` / `choco` / `pacman` / `vcpkg` 等。
   - 凡经由 OS 渠道安装的包一律标记 `scope = "system"` 与 `relocation = { strategy = "reinstall" }`，确保跨机迁移时被明确识别为目标机重装项。
4. **库名优先的任意深度树形注册表**：
   - 规范 Port ID 即相对路径 `<pkg>--<owner>[/<subport>...]`（官方大生态省略 owner 后缀，如 `abseil/*`、`llvm-project/*`、`chromium/*`、`ffmpeg/*`），Store 扁平键采用 `/` → `__`。
   - 禁止扁平代理/重复伞包目录：所有伞包位于 `<family>/build.lua`，组件嵌套在 `<family>/<component>/build.lua`，短名一律在 `ports/aliases.yaml` 显式映射。
5. **Store 与项目工作区隔离**：
   - 所有已安装产物、源码缓存、构建日志与临时构建目录均严格收敛在 `$GCPKG_STORE`（可通过 `--store` / `GCPKG_STORE` / `config.yaml` 配置）与项目 `.gcpkg/` 目录内，绝不写入宿主系统目录或隐藏污染用户主目录。

---

## 2. 原子化 Port 构建入口规范（最高优先级红线）

> **绝对禁止的反模式**：在原子子包中运行原始大仓库的全流程顶层 `CMakeLists.txt` / `configure`（把整个大仓几十上百个库全部重复编译一遍，再在 `post_install` 里把 95% 的产物删掉）。

所有大型多模块仓库（如 `abseil`、`poco`、`protobuf`、`qt`、`opencv`、`ffmpeg`、`llvm-project`、`boost`、`bullet`、`boringssl`、`chromium`、`sagemath`、`texlive`、`unreal-engine` 等）拆分为原子子包时，**必须遵守以下铁律**：

1. **追求最小可复用单元（Target-Level Atomicity）与零重复编译**：
   - 拆分大型仓库或带 CLI/多目标的库时，优先拆到**最小可复用目标单元**（不仅限于粗粒度目录级），避免消费者因只需单个小库或头文件而被迫拉入无关目标或 CLI 工具依赖；高层目录伞包与根伞包一律零重编译组合下层原子单元。
   - 每个原子子包只配置、只编译**本模块自己的目标**，其依赖的同家族子包必须直接复用 `$GCPKG_STORE` 中已安装的产物（通过标准 `find_package(... CONFIG REQUIRED)` / `pkg-config` / IMPORTED 目标链接），严禁重复编译其他子包或用 `post_install` 暴力删除其他子包产物。
2. **精简只去冗余，绝不丢失官方构建配置的有价值功能**：
   - 可以丢弃无关模块、冗余依赖探测、单元测试/示例/文档/CPack 包装。
   - **必须完整保留**官方构建系统的核心工程能力：
     - `VERSION` / `SOVERSION`；
     - `INSTALL_RPATH "$ORIGIN"`（macOS `@loader_path`）与 `CMAKE_BUILD_RPATH_USE_ORIGIN`；
     - 标准 `*Config.cmake` / `*Targets.cmake` / `*ConfigVersion.cmake` 导出（且导出的每一个 target 与路径都真实存在、零断链）；
     - 标准 `pkg-config` `.pc` 文件；
     - 平台宏、架构编译选项（如 SIMD/HWAES）、C++ 标准传播（如 `ABSL_PROPAGATE_CXX_STD`）、ABI 头文件固化（如 Abseil 的 `options.h`）；
     - 真实的组件级开关（通过 `features.yaml` 声明，零硬编码死选项）。
3. **脚本必须具备上游版本韧性（禁止脆性硬编码）**：
   - 禁止硬编码易碎的源文件清单、库名白名单删除表或单一写死版本号。
   - 优先直接复用上游各子目录自身的构建脚本（如 `add_subdirectory(absl/<mod>)`）或动态文件扫描（`gcpkg.atomic.collect_files` / `file(GLOB ... CONFIGURE_DEPENDS)`）。
   - 版本号与 `SOVERSION` 必须通过 `gcpkg.atomic.detect_version` 从上游源码元数据动态提取。
   - 每个原子构建脚本顶部与 `pre_build` 中**必须明确标注并校验适用的上游版本范围**（`gcpkg.atomic.check_version_range`），确保上游小版本增删文件或常规重构时脚本持续可用。
4. **复用公共原子化设施 `lua/gcpkg/atomic.lua`**：
   - 通用版本探测、范围检查、动态文件收集、间接依赖标志聚合与 `.pc` 生成统一沉淀在 `lua/gcpkg/atomic.lua`，同家族子包共享 `_common.lua`，消除样板复制。
5. **零重编译伞包 + 完整下游发现能力**：
   - 顶层伞包（如 `abseil`）绝不重新编译任何源码，仅组合已安装的原子子包，并在需要时生成极简聚合 `Config.cmake`（如 `abslConfig.cmake` 转发到已安装的各个 `absl_<mod>Config.cmake`），保证下游标准 `find_package(absl CONFIG REQUIRED)`（如 `re2`、`protobuf`、`grpc`）开箱即用。
   - **零隐藏伞包依赖**：伞包 `dependencies` 一律保持为空 `[]`，全部子模块均显式列于伞包 `features.yaml` 中（如 `default: true` + `requires: [...]`），保证清晰、灵活、复用。
6. **配置时间红线与 O(N) 依赖图记忆化**：
   - 必须实测并监控每一个原子目标的解压与配置耗时（禁止全量重复解压大压缩包、禁止在配置阶段触发主机探测、禁止 O(N²) 重复 `find_package` 或 O(2^D) 菱形依赖图递归）。
   - 使用 `source.extract_paths` 定向解压本模块所需源码，依赖图安装期通过 `cfg._resolved` 保证每个唯一节点仅访问一次。
7. **按语言与类型因地制宜的真实 `examples/` 规范（严禁“为了例子而例子”）**：
   - 每个原子子包（以及顶层伞包）的示例必须调用该包**真实核心 API 或真实工具能力并附带断言验证**，**严禁**无意义的 `std::cout << "foo OK"` 空壳桩，也**严禁**死板地给非 C/C++ 包硬套 C++/CMake/Meson/GN！
   - 子包示例**严格只引用最小的单个原子包**（例如 `abseil/synchronization` 的示例只依赖 `abseil/synchronization`，严禁偷懒依赖顶层伞包）。
   - **C / C++ 原生库**（`abi_surface: c | cxx | header`）：同一示例目录下共享同一份 `src/main.c`（纯 C 库）或 `src/main.cpp`（C++ 库）与干净 4 行 `gcpkg.yaml`，同时提供 6 种原生构建入口：
     - `build.lua`（`gcpkg build` 直接原生编译）；
     - `CMakeLists.txt`（`gcpkg build --system=cmake`，使用真实官方 `find_package` 与 target）；
     - `meson.build`（`gcpkg build --system=meson`，使用真实 `.pc` 名）；
     - `BUILD.gn` + `.gn` + `gn/`（`gcpkg build --system=gn`；**严禁**命名为 `build/`，避免 Windows 大小写不敏感 `.gitignore` 误忽略 `Build`）；
     - `Makefile`（`gcpkg build --system=makefile`）；
     - `build.sh`（`gcpkg build --cmd="sh build.sh"`，基于 `.gcpkg/inject/gcpkg-env.sh` + `pkg-config --exists` 与 `GCPKG_CPPFLAGS`/`LDFLAGS`/`LDLIBS` 优雅回退）。
   - **Python 库 / CLI**（`py-*`）：使用真实 Python 脚本（`src/*.py` 导入真实模块并断言结果）+ `gcpkg.yaml` + `build.lua` + `run.sh`（利用 Store 注入的 `PYTHONPATH`/`PATH` 运行验证），**绝不**硬塞 C++/CMake/Meson/GN。
   - **CLI 工具 / 应用软件 / 数据集 / 其他语言生态**（Rust/Go/Node/Haskell/OCaml/Lisp/D/Fortran/Zig/Java 等）：使用**该语言/工具自身的原生示例与真实用法**（如 `.rs`/`.go`/`.hs`/`.f90`/`.zig` 或真实 CLI 输入样本 + 输出断言）配合 `gcpkg.yaml` + `build.lua` + `run.sh`。
8. **严格第三方依赖抽离、零隐式工具/渠道依赖、静态元数据归 `features.yaml` 与“谁的问题谁处理”**：
   - 凡上游内嵌的独立第三方库（如 `utf8_range`、`abseil`、`zlib`、`gtest`）必须抽离为独立顶级 Port 并通过 `dependencies` 复用，严禁重复构建；
   - 严禁未显式声明 `suites/cmake` / `suites/meson` / `suites/gn` / `suites/autotools` / `channels/*` 即隐式调用（内核以 `E_UNDECLARED_BUILD_TOOL` / `E_UNDECLARED_CHANNEL` 硬拦截；工具 Port 标 `abi_surface: tool` 归入 `manifest.build_deps`）；
   - 全部静态元数据（`port`、`version`、`version_range`、`license`、`homepage`、`description`、`abi_surface`、`stdlib_support`、`compat_ring`、`source`、`dependencies`、`channels`）一律以 `features.yaml` 为唯一真源，`build.lua` 只写构建过程；
   - 默认版本尽量采用上游最新稳定版（如 `llvm-project` 默认 `23.1.7`），遇构建问题再精准降级；
   - 始终在真正责任方修复导出/构建缺陷（谁的问题谁处理），修改任一家族时通读并清理其全部内外层文件。

---

## 3. 编译器策略：Clang + LLD 一等公民与跨编译器 ABI 防护

1. **Clang + LLD 默认一等公民**：
   - C/C++ 默认 `clang` + `ld.lld`；Rust/Cargo 自动接线 `ld.lld` / `rust-lld`（禁止静默回退到 GNU BFD `ld`）；Haskell/Dlang 等原生工具链同步优先 LLD。
2. **能通过 Patch 用 Clang 静态编译的库，必须优先 Patch 支持 Clang**：
   - `compiler_policy = "gcc-only"` 仅作为万不得已的最后逃生舱（如 Fortran 代码、GCC 编译器插件或确实无法 Patch 的 GCC 专属实现）。
3. **`gcc-only` 动态库默认 + 跨编译器静态混链精准报错（`E_COMPILER_STATIC_MIX`）**：
   - 标为 `compiler_policy = "gcc-only"` 的库默认编译为共享库（`.so`），保持与 Clang 主工程跨 ELF 动态边界安全联编。
   - 若项目或 Port 强行将 `gcc-only` 库设为 `[static]` 并与 Clang `.a` 静态库（或在 Clang 工程中）静态混链，必须在 Gate 1（构图期）与 Gate 2（ELF `.comment` 溯源审计）精确拦截并给出可执行修复提示。

---

## 4. ABI、硬件、闭源驱动、多版本共存与 4 级迁移治理

详见 [docs/ABI_AND_MIGRATION.md](ABI_AND_MIGRATION.md)，核心不可妥协要求如下：

1. **双端环境画像（`HostProfile` vs `ArtifactProfile`）**：
   - 采集并比对 OS/Kernel/page_size、libc（`glibc`/`musl` 版本与解释器）、`libstdc++` 最大符号版本与 `libc++`、`CPU ISA`（禁止隐式 `-march=native`，优先运行时 CPUID 分发）、NUMA（显式 feature + Store 托管 `numactl/libnuma`）、GPU/闭源驱动（NVIDIA 驱动/CUDA/SM、ROCm 等，由对应 SDK port 插件化提供探针）。
2. **四环依赖耦合模型 + 4 级最小介入迁移状态机（严禁一刀切 `patchelf`）**：
   - Ring 0（Store 自洽）→ Ring 1（libc）→ Ring 2（系统硬件库如 `libnuma`/`libdrm`）→ Ring 3（内核/闭源驱动级如 `libcuda.so.1`、`libcudart`、`libnvidia-ml`，几乎必须按版本/SM 比对或强制重编）。
   - 迁移决策严格按 `reuse-direct`（零修改）→ `rewrite-prefix`（仅改文本）→ `patchelf`（仅当 ABI 已证明兼容且确有旧绝对路径）→ `rebuild`（附带逐项 diff 原因）。
3. **`libc`（`glibc` / `musl` / `zig`）与 C++ 标准库双端支持（`libc++` + `libstdc++`）**：
   - 支持 `zig cc` 实现高版本宿主机向低版本 `glibc@2.17/2.28` 及 `musl` 静态构建。
   - 严禁同一链接闭包混用 `glibc` 与 `musl`（`E_LIBC_CONFLICT`），仅允许跨进程边界（`abi_surface = "tool"`）。
   - 每个 Port 明确标注 `abi_surface`（`c` | `cxx` | `header` | `tool`）：纯 C 库跨 `libc++`/`libstdc++` 共享槽位零重复编译；C++ 库通过最小补丁支持双端（`stdlib_support: [libstdc++, libc++]`），冲突必须在 Gate 1 构图期与 Gate 2 链接后 ELF 审计拦截并输出清晰路径与修复建议。
4. **多版本/多配置共存与项目级哈希锁定**：
   - Store 槽位键包含规范 ID + 版本 + ABI 维度 + 全输入配置哈希，允许不同项目在同一个全局 Store 中并发共存不同版本/特性/补丁/ABI 变体。
   - 每个项目独立维护 `gcpkg.yaml` 与 Schema-2 `gcpkg.lock`（支持 `--frozen-lockfile`），多项目共享 Store 但依赖视图 100% 隔离且确定性锁定。

---

## 5. 远程 Store 与全双工远程构建范式

详见 [docs/REMOTE_AND_EMBEDDED.md](REMOTE_AND_EMBEDDED.md)：

1. **首选范式**：SSH 隧道上的全双工 JSON-RPC 2.0 协议（`gcpkg serve --stdio` / 远端 Unix Socket 守护进程），零防火墙端口、零额外鉴权、支持实时结构化日志/取消/增量同步/后续远端 `clangd` LSP 桥接。
2. **构建位置策略（`--build-where=auto|local|remote`）**：支持羸弱开发机 offload 到强力远端服务器构建，以及向无编译器极简目标机本地构建 + 重定位推送；支持 `--sync-gcpkg`、`--remote-gcpkg`、`--sync-ports` 细粒度控制。

---

## 6. 生态扩展与原子化演进路线

1. **极致最小单元原子化深化**：
   - 持续将目录级多目标家族向目标级最小可复用单元演进（如 `abseil` 在现有 24 端口基础上进一步细拆 `base`/`strings`/`debugging`/`flags`/`log` 内含的多个独立编译目标，原目录保留为零重编目录级伞包）；
   - 全面消除历史遗留的 `post_install` 产物裁剪脚本，统一迁移至精简原子构建入口。
2. **大型生态全树原子化路线图**：
   - **`llvm-project`（23.1.7+）**：对齐官方 Monorepo 树形目录结构（`llvm` / `clang` / `clang-tools-extra` / `lld` / `compiler-rt` / `libunwind` / `libcxxabi` / `libcxx` / `flang` / `mlir` / `lldb` / `polly` / `bolt` / `openmp` / `libc`）的细粒度组件复用；
   - **Chromium**（`depot_tools` + 原子化组件与 GN 规则）、**SageMath**（数学计算全栈原子化）、**TeX Live**（排版引擎与工具链原子化）、**Unreal Engine**（UBT/UHT 构建规则插件、核心模块拆分与第三方库去重）。
3. **多语言生态与真实示例覆盖**：
   - 完善 C/C++、Rust、Go、Zig、Python、Node.js、Haskell、OCaml、Common Lisp、Dlang、Fortran 及科学计算（LAPACK/SuiteSparse）工具链与库生态，所有 Port 均配备贴合其语言与用途的真实可执行示例。

---

## 7. 当前已落地系统能力清单

以下为当前主干已实现的核心架构与系统能力：

1. **微内核与可扩展构建系统 + 安装渠道插件（零内核硬编码）**：
   - 微内核扩展统一收口于与 `ports/` 齐平的 `core-ports/`（统一命名空间、互相引用）：[core-ports/systems/build-systems.yaml](../core-ports/systems/build-systems.yaml) 已声明并实装 **17 套** 版本化构建系统插件（含 4 个冷启动自举根 `systems/cc`、`systems/make`、`systems/autotools`、`systems/external` 与 13 套高层构建系统）；[core-ports/channels/install-channels.yaml](../core-ports/channels/install-channels.yaml) 与 `lua/gcpkg/channels.lua` 已实装 **19 个版本化安装渠道端口**；`core-ports/triplets/` 已实装 **10 个目标平台 Triplet 插件端口**；`core-ports/suites/` 收录 **22 个组合元包**。
2. **原子化工程基础设施与多构建系统项目驱动**：
   - `lua/gcpkg/atomic.lua`：统一提供 `detect_version`、`version_ge`/`version_lt`/`version_in_range`/`version_dispatch`、`check_version_range`、`collect_files`、`find_dep`、`collect_dep_flags`、`write_pkgconfig`。
   - `lua/gcpkg/port.lua`：提供 `_G.GCPKG_PORT_DIR` 自动注入（支持同家族共享 `_common.lua` 且自动计入 `buildHash` 缓存失效）与 `cfg._resolved` O(N) 菱形 DAG 会话级记忆化。
   - `lua/gcpkg/project.lua`：同时支持 `gcpkg.lua` / `build.lua` 原生入口，并支持对同一项目目录按需通过 `--system=cmake|meson|gn|makefile` 或 `--cmd="sh build.sh"` 无缝切换构建系统。
   - **标杆实现**：`ports/abseil/`（`abseil/headers` + 22 个严格无环原子模块 + 零重编 `abslConfig.cmake` 聚合伞包；全部 22 个原子 `features.yaml` 支持选择 `cmake` / `cc` / `system` / `apt` / `dnf` / `brew` / `pacman` / `vcpkg` 构建与安装方式；全部 24 个端口均配备最小原子依赖的 6 构建系统统一 `examples/`）。
3. **Clang + LLD 一等公民与跨编译器安全门禁**：
   - C/C++ 默认 `clang` + `ld.lld`；Rust/Cargo 规则（`core-ports/systems/cargo/rules.lua`）自动接线 `ld.lld` / `rust-lld` 覆盖主程序与 `build.rs`；Haskell/Dlang 同步支持 LLD。
   - 已实现 `compiler_policy = "gcc-only"` 自动共享库（`.so`）默认策略 + Gate 1（`project.lua` / `port.lua` 构图期）与 Gate 2（`elf.lua` `.comment` 节溯源 + `compat.verify_artifact`）双重 `E_COMPILER_STATIC_MIX` 拦截。
4. **ABI / 兼容性 / 多变体共存 / 4 级迁移内核**：
   - `lua/gcpkg/abi.lua`、`host_facts.lua`、`elf.lua`、`compat.lua`、`relocate.lua`、`lockfile.lua`、`store.lua` 已完整实现：
     - `HostProfile` 与 `ArtifactProfile` 采集及偏序比对；
     - 四环耦合模型（Ring 0..3，含 `driver_binding = "hard" | "dlopen-stub"`）与 4 级迁移状态机（`reuse-direct` / `rewrite-prefix` / `patchelf` / `rebuild`）；
     - 碰撞免疫的 ABI 变体槽位键（纯 C `abi_surface = "c"` 跨 `libc++`/`libstdc++` 共享去重，`cxx` 严格隔离）；
     - Schema-2 `gcpkg.lock` 与 `--frozen-lockfile`；
     - `E_LIBC_CONFLICT`、`E_CXX_STDLIB_CONFLICT`、`E_COMPILER_STATIC_MIX`、`E_ISA_INCOMPATIBLE`、`E_GLIBC_TOO_NEW`、`E_DRIVER_ABI_MISMATCH` 结构化诊断与修复建议。
5. **全生态注册表规模**：
   - 已收录 **1,590+ 个规范端口** 与 **1,600+ 条显式别名**，覆盖 C/C++ 基础库、`llvm-project`（23.1.7 官方原子目录树 130 端口）、`chromium`（226 原子端口）、CUDA/GPU/oneAPI、SageMath/CAS 与 LAPACK/SuiteSparse 科学计算、Rust/Go/Zig/Python/Node/Haskell/Lisp/OCaml/Dlang/Fortran 工具链、k8s/Docker DevOps 以及桌面/CLI 应用软件。

