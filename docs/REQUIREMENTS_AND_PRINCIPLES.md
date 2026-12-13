# gcpkg 架构原则与工程规范

> 本文档定义 `gcpkg` 的核心架构边界、原子化 Port 设计规范、插件运行时契约、编译器与 ABI 兼容治理模型、4 级迁移机制、远程构建范式及生态路线图，面向所有开发者与 Port 贡献者。

---

## 1. 产品定位与纯微内核边界

1. **定位**：`gcpkg` 是面向 AI Agent 与开发者的**纯微内核原子化元包管理器与通用插件宿主运行时**（`0BSD` 协议），统一管理 C/C++ 库、多语言工具链、构建系统插件、硬件 SDK、应用软件以及可执行服务/任务插件（`gcpkg run`）。
2. **纯净微内核（零领域硬编码、零孤立注册表）**：
   - C++ 本体（`Source/Core/`）仅保留 Lua 5.4 多 VM 并发调度、原生 `.so` 插件虚表宿主（`gcpkg_vtable` / `lua_capi`）、YAML/JSON 解析、进程/文件系统原语与最小自举 IO 能力（`libarchive`、`libcurl`、`EVP_sha256`）。
   - `lua/` 严格收敛为 **17 个**平台与领域无关的核心文件（`main`、`bus`、`abi`、`plugins`、`runner`、`features`、`graph`、`store`、`cli`、`config`、`exec`、`paths`、`fs`、`util`、`json`、`yaml`、`log`），**严禁在 `lua/` 内硬编码任何具体构建系统、安装渠道、编译器/工具链、平台路径格式、代理格式、下载/解压机制或具体 ABI 枚举**。
   - 全部微内核扩展插件独立维护在与 `ports/` 齐平的 `core-ports/` 下（与 `ports/` 共享统一命名空间、可自由互相引用），共 **7 个正交顶层目录**，每个插件通过自身 `features.yaml` + `plugin.lua` 自描述激活（零集中孤立 YAML 表）：
     - `core-ports/platforms/`：OS 平台适配插件（`linux`、`macos`、`windows`、`freebsd`）；
     - `core-ports/plugins/`：核心引擎插件（`c-toolchain`、`proxy`、`recipe-engine`、`relocate`、`source-acquire`、`workspace`）；
     - `core-ports/channels/`：OS 包管理器、外生态与远程传输渠道插件（`apt`、`dnf`、`pacman`、`brew`、`winget`、`scoop`、`choco`、`system`、`pkgconfig`、`vcpkg`、`conan`、`github`、`ssh` 等）；
     - `core-ports/systems/`：全部构建系统适配器（冷启动根 `cc`/`make`/`autotools`/`external` + `cmake`/`meson`/`gn`/`cargo`/`zig`/`go`/`npm`/`python`/`cabal`/`dune`/`dub`/`fpm`/`asdf`/`auto`）；
     - `core-ports/triplets/`：目标平台/ABI Triplet 插件（`native`、`x64-linux-clang`、`x64-linux-musl-clang`、`arm64-linux-clang` 等）；
     - `core-ports/toolchains/`：核心编译器、链接器、构建/归档/下载工具与语言工具链（`llvm-project`、`gcc--gnu`、`cmake--kitware`、`tar--gnu`、`curl--curl`、`patchelf--nixos` 等）；
     - `core-ports/system-lib/`：操作系统与硬件接口基础库（`numactl`、`systemd`、`dbus--freedesktop`、`liburing--axboe`、`wayland--freedesktop` 等）。
   - **CLI 参数严禁写死具体构建系统、安装渠道或平台枚举**：命令行只定义通用参数槽位（如 `--system=<name>`、`--ports DIR` / `-P DIR`、`--store=...`），所有子命令与提供者均由插件总线动态发现。
3. **通用插件运行时与依赖严格分离**：
   - 支持编译期原生 `.so` 插件注册（`native_plugin` / `native_plugins` -> Store 索引 + 加载前全轴 ABI 校验 + 下游 `ctx.plugin(...)` 零重编译直接调用）与可执行端口（`executable: true`、`run_mode: service | task`）。
   - 严格区分 `build_dependencies` / `build_requires`（仅编译期可见）与 `runtime_dependencies` / `runtime_requires`（运行期环境与跨 Store 运行期迁移闭包），`gcpkg run` 严格实行先安装后运行（`E_NOT_INSTALLED`）。
   - 支持多次 `--ports DIR1 --ports DIR2`（或 `-P`）挂载项目私有/测试插件仓库，严禁以私有测试插件污染公共 `ports/` 仓库。
4. **多种安装渠道与多构建方式选择**：
   - 合理场景下通过 `features.yaml` 暴露互斥的构建方式与安装渠道（如 `cmake` / `make` / `cc` / `binary` / `system` / `apt` / `dnf` / `brew` / `winget` / `pacman` / `vcpkg`）。
   - 凡经由 OS 渠道安装的包一律标记 `scope = "system"` 与 `relocation = { strategy = "reinstall" }`。
5. **库名优先的任意深度树形注册表**：
   - 规范 Port ID 即相对路径 `<pkg>--<owner>[/<subport>...]`（官方大生态省略 owner 后缀，如 `abseil/*`、`ffmpeg/*`、`llvm-project/*`、`chromium/*`），Store 扁平键采用 `/` → `__`。
   - 禁止扁平代理/重复伞包目录：伞包位于 `<family>/build.lua`，组件嵌套在 `<family>/<component>/build.lua`，短名一律在 `ports/aliases.yaml` 显式映射。
6. **Store 与项目工作区严格隔离**：
   - 所有产物、缓存、构建日志与临时目录均严格收敛在 `$GCPKG_STORE` 与项目 `.gcpkg/` 内，绝不写入宿主系统目录、`/tmp/gcpkg*` 或隐藏污染用户主目录。

---

## 2. 原子化 Port 构建入口规范（最高优先级红线）

> **绝对禁止的反模式**：在原子子包中执行原始大仓库的全流程顶层 `CMakeLists.txt` / `./configure` / 根 `Makefile`（把整个大仓几十上百个库重复配置与编译一遍，再在 `post_install` 里用 `rm` 把无关产物删掉）。

所有大型多模块仓库（如 `abseil`、`ffmpeg`、`poco`、`protobuf`、`qt`、`opencv`、`llvm-project`、`boost`、`bullet`、`boringssl`、`chromium`、`sagemath`、`texlive`、`unreal-engine` 等）拆分为原子子包时，**必须遵守以下铁律**：

1. **追求最小可复用单元（Target-Level Atomicity）、零重复配置与零重复编译**：
   - 拆分大型仓库或带 CLI/多目标的库时，拆到**最小可复用目标单元**，避免消费方被无关目标或 CLI 工具依赖污染；高层目录伞包与根伞包一律零重编译组合下层原子单元。
   - 每个原子子包**绝不得运行上游大仓的顶层配置脚本或全量构建脚本**，只配置、只编译**本模块自己的目标**，其依赖的同家族子包直接复用 `$GCPKG_STORE` 中已安装的产物（`find_package(... CONFIG REQUIRED)` / `pkg-config` / 显式依赖 prefix），严禁重复编译其他子包或用 `post_install` 删除其他子包产物；子包 `features.yaml` 中绝不出现其他同家族组件的开关项。
2. **精简只去冗余，绝不丢失官方构建配置的有价值功能**：
   - 丢弃无关模块、冗余宿主探测、单元测试/示例/文档/CPack 包装。
   - **必须完整保留**官方核心工程能力：
     - `VERSION` / `SOVERSION` 与符号版本脚本（如 `.ver`）；
     - 纯相对路径 `INSTALL_RPATH "$ORIGIN"`（含 `$ORIGIN/../../<dep-key>/lib`，macOS `@loader_path`）与 `LLD` 链接；
     - 标准 `*Config.cmake` / `*Targets.cmake` / `*ConfigVersion.cmake` 导出（带全局属性防重入守卫与相对路径 `PATHS`）；
     - 标准可重定位 `pkg-config` `.pc` 文件（`${pcfiledir}/../..` 与正确的 `Requires:` 链）；
     - 平台宏、架构编译选项、C++ 标准传播与 ABI 头文件固化；
     - 真实的本组件级开关（通过 `features.yaml` 的 `options:`/`features:` 声明，零硬编码死选项）。
3. **脚本必须具备上游版本韧性（禁止脆性硬编码）**：
   - 禁止硬编码易碎的源文件清单、库名白名单删除表或单一写死版本号。
   - 优先复用上游子目录构建脚本（如 `add_subdirectory(absl/<mod>)`、`lib<comp>/Makefile` + `ffbuild/library.mak`）或动态文件扫描（`gcpkg.atomic.collect_files`）；版本号与 `SOVERSION` 动态提取，并声明校验 `version_range`（`gcpkg.atomic.check_version_range`）。
4. **共享家族设施与静态数据外置**：
   - 通用原子工具沉淀在 `core-ports/plugins/recipe-engine/atomic.lua`，同家族子包共享 `_common.lua`（修改 `_common.lua` 自动计入缓存哈希）；一切静态平台/组件/渠道映射表统一放进 YAML（如 `ports/ffmpeg/platform_macros.yaml`），严禁把大段静态数据硬编码在 Lua 脚本里。
5. **零重编译伞包 + 完整下游发现能力**：
   - 顶层伞包（如 `ports/abseil/build.lua`、`ports/ffmpeg/build.lua`）绝不重新编译任何源码，仅组合已安装原子子包并生成可重定位聚合 `*Config.cmake`。
   - **零隐藏伞包依赖**：伞包 `dependencies` 一律保持为空 `[]`，全部子模块均显式列于伞包 `features.yaml` 中。
6. **配置时间红线与 O(N) 依赖图记忆化**：
   - 必须实测并监控每个原子目标的解压与配置耗时：使用 `source.extract_paths` 定向解压本模块所需文件，依赖图通过 `cfg._resolved` 保持 O(N) 记忆化，并通过 `subCfg.requests` 特性传播确保菱形依赖图自动收敛至单一变体。
7. **按语言与类型因地制宜的真实 `examples/` 规范**：
   - 每个原子子包（以及顶层伞包）的示例必须调用该包**真实核心 API 或真实工具能力并附带断言验证**，只引用该最小原子包本身，严禁空壳桩。
   - **C / C++ 原生库**：同目录提供 `gcpkg.yaml`、`src/main.*` 与 6 种原生构建入口（`build.lua`、`CMakeLists.txt`、`meson.build`、`BUILD.gn` + `.gn` + `gn/`、`Makefile`、`build.sh`）。
   - **Python / CLI / 其他语言生态**：使用该语言/工具原生示例脚本与真实断言（零 C++/CMake 垃圾文件）。
8. **第三方依赖抽离、零隐式工具/渠道依赖、静态元数据归 `features.yaml` 与“谁的问题谁处理”**：
   - 独立第三方库一律抽离为独立顶级 Port 并通过 `dependencies` 复用；
   - 严禁未显式声明 `systems/*` / `channels/*` 即隐式调用（内核以 `E_UNDECLARED_BUILD_TOOL` / `E_UNDECLARED_CHANNEL` 硬拦截）；
   - 全部静态元数据以 `features.yaml` 为唯一真源，`build.lua` 只写构建/运行过程；
   - 始终在真正责任方修复导出/构建缺陷，零系统库穿透（所有依赖库必须由 gcpkg port 托管）。

---

## 3. 编译器策略：Clang + LLD 一等公民与跨编译器 ABI 防护

1. **Clang + LLD 默认一等公民**：
   - C/C++ 默认 `clang` + `ld.lld`；Rust/Cargo 自动接线 `ld.lld` / `rust-lld`；Haskell/Dlang 同步优先 LLD；构建产物需确认 `.comment` 含 `LLD`。
2. **能通过 Patch 用 Clang 静态编译的库，必须优先 Patch 支持 Clang**：
   - `compiler_policy = "gcc-only"` 仅作为最后逃生舱（如 Fortran 代码或无法 Patch 的 GCC 专属实现）。
3. **`gcc-only` 动态库默认 + 跨编译器静态混链精准报错（`E_COMPILER_STATIC_MIX`）**：
   - 标为 `compiler_policy = "gcc-only"` 的库默认编译为共享库（`.so`）；若被强行静态混链进 Clang 闭包，Gate 1（构图期）与 Gate 2（ELF `.comment` 溯源）精确拦截。

---

## 4. ABI、硬件、闭源驱动、多版本共存与 4 级迁移治理

详见 [docs/ABI_AND_MIGRATION.md](ABI_AND_MIGRATION.md)：

1. **动态 ABI 轴 + 双端环境画像（`HostProfile` vs `ArtifactProfile`）**：
   - `lua/gcpkg/abi.lua` 仅提供通用偏序比较，所有具体维度（OS/Kernel、libc、C++ stdlib、CPU ISA、NUMA、NVIDIA CUDA/SM 等）均由插件 port 通过 `abi.register_axis(...)` 动态注册。
2. **四环依赖耦合模型 + 4 级最小介入迁移状态机**：
   - Ring 0（Store 自洽）→ Ring 1（libc）→ Ring 2（系统硬件库）→ Ring 3（内核/闭源驱动如 `libcuda.so.1`，区分 `driver_binding = "hard" | "dlopen-stub"`）。
   - 迁移决策严格按 `reuse-direct` → `rewrite-prefix` → `patchelf` → `rebuild`；涉及 Ring-3 制品的迁移与插件加载自动触发完整硬件驱动探测。
3. **`libc`（`glibc` / `musl` / `zig`）与 C++ 标准库双端支持（`libc++` + `libstdc++`）**：
   - 严禁同一链接闭包混用 `glibc` 与 `musl`（`E_LIBC_CONFLICT`）；纯 C 库（`abi_surface: c`）跨 `libc++`/`libstdc++` 共享槽位零重复编译。
4. **多版本/多配置共存与项目级哈希锁定**：
   - 碰撞免疫的 Store 槽位键支持多版本、多特性、多 ABI 变体并存；项目独立维护 `gcpkg.yaml` 与 Schema-2 `gcpkg.lock`（支持 `--frozen-lockfile`）。

---

## 5. 远程 Store 与全双工远程构建范式

详见 [REMOTE_AND_EMBEDDED.md](REMOTE_AND_EMBEDDED.md) 与 [PLUGINS_AND_RUNTIME.md](PLUGINS_AND_RUNTIME.md)：

1. **统一跨机 Store 架构**：`migrate`、`install --store ssh://...` 与 `run --store ssh://...` 均通过可插拔 `remote_transfer` 提供者（如 `core-ports/channels/ssh`）调度，内核零硬编码协议。
2. **全双工远程构建与位置策略**：支持 `ssh-stdio` / `ssh-exec` / `tcp-rpc` 与 `--build-where=auto|local|remote`，支持 `--sync-gcpkg`、`--remote-gcpkg`、`--sync-ports` 细粒度控制。

---

## 6. 生态扩展与原子化演进路线

1. **极致最小单元原子化深化**：持续推进目标级最小可复用单元拆分，全面消除历史遗留的 `post_install` 裁剪脚本。
2. **大型生态全树原子化**：深化 `llvm-project`、`chromium`、`ffmpeg`、`abseil`、`qt`、`opencv`、`sagemath`、`texlive`、`unreal-engine` 的细粒度组件复用。
3. **多语言生态与真实示例覆盖**：完善 C/C++、Rust、Go、Zig、Python、Node.js、Haskell、OCaml、Common Lisp、Dlang、Fortran 与科学计算全栈工具链与真实示例。

---

## 7. 当前已落地系统能力清单

1. **17 文件纯微内核 + 7 类 `core-ports/` 插件体系**：
   - `lua/` 17 个纯微内核文件（0 领域硬编码、0 孤立 YAML）；
   - `core-ports/` 已完整落地 **4 个平台插件**（`platforms/`）、**6 个核心引擎插件**（`plugins/`）、**22 个渠道插件**（`channels/`）、**18 个构建系统插件**（`systems/`）、**10 个 Triplet 插件**（`triplets/`）、**376 个工具链端口**（`toolchains/`）与 **195 个系统级库端口**（`system-lib/`）。
2. **通用插件宿主与多 Store 运行时（`gcpkg run`）**：
   - 编译期原生 `.so` 插件（`gcpkg_vtable` / `lua_capi` + 导出白名单 + Store 插件索引 + 全轴 ABI 校验 + 迁移重定位）；
   - 长期运行 `service` 与前台 `task` 编排、严格 `install`-before-`run`（`E_NOT_INSTALLED`）、`build_dependencies`/`runtime_dependencies` 严格分离、重复 `--ports` / `-P` 与跨机 `ssh://` 分发。
3. **两大原子化标杆家族**：
   - **`ports/abseil/`**（CMake 生态标杆）：`abseil/headers` + 22 个严格无环原子模块 + 零重编 `abslConfig.cmake` 聚合伞包 + 多构建方式/多渠道 + 全套 6 构建系统示例；
   - **`ports/ffmpeg/`**（非 CMake 大仓标杆）：`platform_macros.yaml` + 纯 Lua 3 态 `check_deps` 求解器 + 单组件 `atomic.mk`，零 `./configure`、零根 `Makefile`、零 `post_install rm`、定向 `extract_paths`、`$ORIGIN` RPATH + `LLD` + 符号版本 + `.pc`/`*Config.cmake` + 零重编聚合伞包，支持 `nv-codec-headers--ffmpeg`（`[cuvid]` NVDEC 硬解）与 `x264--videolan`（`[x264]`）。
4. **C++ 多 VM 并发 + 动态 ABI 轴 + Gate 1/2 门禁**：
   - `sys.scan_ports` / `sys.parallel_map` / `sys.parallel_dag` 多核并发；
   - 动态轴驱动 `abi.lua`（含 `c-toolchain` 轴与 `ports/nvidia` Ring-3 CUDA 轴）、菱形图特性自动收敛、4 级迁移状态机、Schema-2 `gcpkg.lock` 与全套结构化错误码。
5. **全生态注册表规模**：
   - 已收录 **1,630+ 个规范端口**与显式 `aliases.yaml` 别名表，覆盖 C/C++ 基础库、`llvm-project`、`chromium`、`abseil`、`ffmpeg`、CUDA/GPU/NVDEC、科学计算、多语言工具链与桌面/CLI 应用软件。
