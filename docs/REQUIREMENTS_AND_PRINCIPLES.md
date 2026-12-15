# gcpkg 架构原则与工程规范

> 本文档定义 `gcpkg` 的核心架构边界、六条架构红线、功能点原子化 Port 铁律、编译器与多轴 ABI 治理模型、通用形式化验证（`--formal-test`）、跨机分布式规范以及 9 道质量门禁，面向所有开发者与 Port/Plugin 贡献者。

---

## 1. 产品定位

`gcpkg` 是面向 AI Agent 与开发者的**纯微内核原子化元包管理器与通用插件宿主运行时**（`0BSD` 协议），统一管理 C/C++ 原生库、多语言编译器与工具链、构建系统插件、OS/硬件边界库、可重定位数据资产、应用软件以及长期运行的 `service` / 前台 `task` 可执行插件（`gcpkg run`）。

---

## 2. 六条架构红线

### 红线 1 — 极简纯微内核边界

- **C++20 核心（`Source/Core/`，13 文件）**严格限定在 **7 组不可再分 OS/VM 原语**：
  1. Lua 5.4 VM、封印沙箱与多核 Worker 调度池（`scan_ports`、`parallel_map`、`parallel_dag`）；
  2. 原生模块加载（`RTLD_NOW | RTLD_LOCAL` / `LoadLibraryW`）与只增不减版本化虚表（`gcpkg_plugin_api_t` v1.2 / `gcpkg_rpc_v1` / `lua_capi`）；
  3. 写边界校验文件系统（支持不跟随末端软链的安全删除 `is_symlink` / 父目录校验）与跨平台 OS 建议文件锁（POSIX `flock` / Win32 `LockFileEx`）；
  4. 独立进程组、默认 `clean_env = true`、空 `PATH` = 0 搜索目录、全时单文件完整路径可执行白名单（`E_UNREGISTERED_EXECUTABLE`，禁止裸名/通配符/整目录注册）、`--formal-test` 下内核 Seccomp-BPF / JobObject 封禁、`ProcessLimits` 资源限额、非阻塞字节流管道、`stdin_isatty`/`stdin_read`/`poll_channels(..., include_stdin)` 与 `pid_alive`；
  5. 单调时钟与零轮询原子中断信号处理；
  6. 原始宿主引导事实（`uname`、`path_sep`、`nproc`、`pid`、`exe_path`、`cwd`）；
  7. 高性能 YAML / JSON 编解码与零外部依赖纯 C++ SHA-256。
- C++ 本体仅链接 `liblua5.4` 与 `libyaml-cpp`，严禁链接网络、解压、加解密或具体领域三方库。
- **Lua 微内核（`lua/`，25 个文件）**仅负责三层身份 DAG、五闭包投影、特性求解、动态多轴 ABI 代数、作用域服务总线、封印 `_ENV` 沙箱、操作安全守卫（`safety.lua`）、零副作用形式化验证引擎（`formal.lua`/`sim_env.lua`）、内省审计（`inspect.lua`）、Store 原子提交与自包含 `run` 调度，**严禁在微内核（含 `formal.lua`）硬编码具体 OS、架构、编译器、环境变量名（如 `CPATH`/`LIBRARY_PATH`）、目标预置画像表（`PRESETS`）、构建系统、协议、代理或下载/解压工具**。
- CLI 参数仅保留通用槽位（如 `--formal-test`、`--safe`、`--ports`、`--store`、`--control-store`、`--target`、`--provider`、`--mode`、`--pin`），领域命令、形式化策略与能力提供者均由已安装插件动态注册。

### 红线 2 — 未安装绝不生效

- 启动时绝不扫描或激活源码仓库中尚未安装进目标 `--store` 的插件。
- 空 Store 的活跃插件数为 `0`，仅可使用微内核原生命令。
- 任何构建系统、安装渠道、工具链驱动、远程 Store 协议（`ssh://` / `ws://` / `adb://`）及领域 CLI 命令，必须先完整安装进目标 Store 且依赖闭包 100% 完好才能生效；若插件依赖链残缺，微内核返回 `E_BROKEN_PLUGIN_DEPENDENCY`；调用未安装命令返回 `E_COMMAND_NOT_INSTALLED`。

### 红线 3 — 依赖了才能使用（Per-Port Strict Scope Isolation）

- 每个 Port 在构建与运行阶段只可见自身声明依赖闭包 `scope(P)` 内精确锁定的 `manifest.key`。
- 调用闭包之外的任何插件或工具都会被微内核以 `E_UNDECLARED_PLUGIN_DEPENDENCY` / `E_UNDECLARED_BUILD_TOOL` / `E_UNDECLARED_CHANNEL` 硬拦截。
- 严禁静默穿透宿主机 `/usr/bin`、`/usr/include`、`/usr/lib`；通过 `clean_env = true` 与包级隔离投影（Package-Scoped Shadow Projection）封锁一切未声明宿主工具与头文件泄漏。
- Store 与工作区严格隔离：全部缓存、源码、构建、产物、日志与锁文件严格收敛在 `$GCPKG_STORE` 与项目 `.gcpkg/` 目录内，绝不写入宿主系统目录或 `/tmp/gcpkg*`。

### 红线 4 — 三正交根目录与软件/插件分离

| 根目录 | 职责边界 | 典型内容 |
| :--- | :--- | :--- |
| **`plugins/`** | 纯 `gcpkg` 扩展插件（Lua 或小型原生 `.so` 桥接，不含上游软件源码） | 环境因子（`binfmt`/`os`/`arch`/`runtime`/`hw`/`profiles`）、源码获取（`acquire`/`vcs`）、渠道（`channels`）、工具链驱动（`toolchain`）、构建系统（`systems`）、配方引擎（`recipe`）、工作区（`workspace`）、远程与迁移（`store`/`relocate`/`migrate`）、运行时扩展（`sandbox`/`io`/`ipc`/`flash`） |
| **`sys-ports/`** | OS / 内核 / 硬件 / 驱动边界库与 OS 包管理器 CLI 薄封装 | `glibc`、`nvidia-driver`、`util-linux/*`、`ncurses--gnu/*`、`wayland--freedesktop/*`、`apt-cli`、`sudo-cli` |
| **`ports/`** | 全部上游第三方软件本体与可重定位数据 Port | 编译器与工具（`llvm-project/*`、`gcc--gnu`、`cmake--kitware`、`ninja--ninja-build`、`pkgconf/*`、`openssh--openssh`、`git--git`、`curl`）、基础与应用库（`abseil/*`、`ffmpeg/*`、`openssl/*`）、数据资产（`ca-certificates`、`tzdata` 等） |

- 规范 Port ID 即相对路径（如 `ports/zlib--madler`、`ports/abseil/strings`、`plugins/systems/cmake`、`sys-ports/nvidia-driver`），大生态仓库允许省略 `--<owner>` 后缀，短别名集中声明于 `ports/aliases.yaml`。
- 私有或回归测试插件须通过多次 `--ports DIR` 独立挂载，严禁污染公共 `ports/` 仓库。

### 红线 5 — 静态元数据与主动行为彻底分离（`.lua` 零静态值硬编码）

- **唯一静态真源（`.yaml`）**：版本号、URL、SHA-256、依赖端口 ID、二进制名表、源码文件清单、平台宏映射、渠道包名表、ISA 数据与配额常量**全部外置于 `.yaml`**（`features.yaml`、`facts.yaml`、`atoms.yaml`、`platform_macros.yaml`），**严禁在 `.lua` 中硬编码静态值**（例如禁止 `ctx.dep("ports/7zip--ip7zip")` 等静态字符串直写，统一从 YAML 驱动读取）。
- **主动行为归属本 Port 自身 Lua**：每个 Port 必须通过自身的 `*.lua` 主动定义构建与使用行为（`build.lua` 含 `resolve_inputs`/`build`/`formal_install` + 双契约 `use.lua` 含 `consume` 与 `activate` / `plugin.lua` 含 `init` 与 `formal_verify` / `run.lua`），绝不允许只写纯 YAML 配置清单把逻辑推入内核或其他组件。`gcpkg check` 通过门禁 `E_PORT_MISSING_BEHAVIOR_LUA` 强制校验。

### 红线 6 — 普适代码行级功能点原子化与第三方库严格唯一归属（完整宪法见 [ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md)）

- **代码行级功能归属公理（严禁按模块、严禁按文件名！）**：
  - **具体原子化的标准必须以每一行库的具体代码实现的功能为准，不能以模块为单位，也不能以文件名称作为标准！**
  - 每一个不可再分的单一功能点（算法、数据结构、字典/查找表、编解码阶段、匹配器、解析器、协议/认证/代理/TLS 后端、归档格式、历史版本或独立 CLI 子功能）均须独立成原子（例如 `zstd` 的 `hist`、`ddict`、`huf-decompress`、`fse-compress`、`fse-decompress`、`huf-compress` 等）。
  - 既**严禁**按上游目录/模块或“≤5 文件”将多个功能合桶（名称或描述含 `A & B`、`A, B, C`、`v01-v04`、`*-misc`/`*-core` 杂烩一律不合格），也**严禁**仅凭文件名把单文件内混装的多独立功能（如 `xxhash.c`、`patchelf.cc`、`zstd_compress.c`、`bzlib.c`）糊成单个原子——必须逐行审读代码并通过 §7.0.4 声明式 Patch 按代码功能边界拆解！
- **第三方库严格唯一归属且绝不乱放**：
  - 不属于本 Port 的第三方库（如 `xxhash`、`libb2`、`libdivsufsort`、`zlib`、`zstd`、`openssl`、`grpc`、`cpp-httplib`）**只能归属其唯一顶级 `ports/<pkg>--<owner>`**，严禁在消费方 Port 内编译 vendored 源码或设立越权包装子包；
  - 第三方依赖边**只能挂在代码行中真正 `#include`/调用它的精确功能原子**（及对应薄组装层）上，严禁乱挂到不引用该第三方的原子、L0 `config`/`headers` 或其他 Port！
- **强制基于真实上游源码逐行分析 + 真机 `gcpkg install` 编译验收**：所有原子边界、`extract_paths`、依赖边、L0 渲染 `config.h`、`when:` 平台/架构门控与解耦 Patch 必须基于真实锁定版本上游源码得出，且经真实 `gcpkg install` 编译链接与 API/CLI 断言通过。
- 领域原子化门禁由可安装策略插件 `plugins/policy/atomic`（`gcpkg check --policy atomic`）提供，微内核保持零领域知识。

---

## 3. 正交防组合爆炸原则

1. **目标平台画像六维因子分解**：
   - 将目标环境正交拆分为 `binfmt`（ELF / Mach-O / PE / Wasm）× `os`（Linux / macOS / Windows / FreeBSD / Android）× `arch`（x86_64 / aarch64 / armv7 / riscv64 / ppc64 / ppc64le / loongarch64 / wasm32）× `runtime`（libc 与 C++ stdlib）× `hw`（CUDA / ROCm / Vulkan / Metal）× `profiles/compose`，使扩展成本保持线性 `O(Σ N_i)`。
   - 新增操作系统、CPU 架构或硬件加速器时，仅需增加对应插件目录，无需修改 C++ 或 Lua 微内核。
2. **归档能力正交分解与参数化契约**：
   - 将归档拆分为 `@container:<fmt>` × `@compress:<alg>`，由 `gnu-tar`、`libarchive`、`7zip-archive` 等插件声明能力并提供复合加速，配合参数化能力 `@cap{traits}` 与许可策略门禁（`E_LICENSE_POLICY_DENIED`）。
3. **数据驱动谓词与分层宏继承**：
   - `features.yaml` 使用通用纯数据 `when:` / `host_when:` 特征谓词；
   - 原子大仓的 `platform_macros.yaml` 采用分层继承链（`base → posix → kernel → os → libc → bits → endian → family → arch`），避免按具体发行版或机器写死分支。

---

## 4. 原子化 Port 九条铁律

> **绝对禁止的反模式**：在多模块大仓的原子子包中执行上游根目录的顶层 `CMakeLists.txt`、`./configure` 或全量 `Makefile`，编译整仓后再在 `post_install` 中用 `rm` 删除兄弟模块产物。

所有大型多模块仓库（如 `abseil`、`ffmpeg`、`llvm-project`、`openssl`、`protobuf`、`poco`、`qt`、`opencv`、`boost`、`chromium` 等）拆分为原子子包时，必须严格遵守以下九条铁律：

1. **零单体重复配置与零重复编译**：每个原子子包仅配置、仅编译本模块自身目标，通过 `$GCPKG_STORE` 中已安装的同家族前置槽位（`find_package(... CONFIG REQUIRED)` / `pkg-config` / 显式依赖 prefix）直接复用依赖；子包 `features.yaml` 中严禁出现其他兄弟组件的开关项。违反门禁触发 `E_ATOMIC_MONOLITH_CONFIGURE`。
2. **严禁 `post_install` 裁剪邻居产物**：构建脚本必须只产出本模块文件，严禁在 `post_install` 中删除其他库或 `bin/`。违反门禁触发 `E_ATOMIC_PRUNE_FORBIDDEN`。
3. **版本韧性动态解析**：严禁硬编码易碎的源文件清单或单一版本号；优先复用上游子目录清单（如 `add_subdirectory`、`lib<comp>/Makefile`、`build.info`）或动态文件扫描（`atomic.collect_files`），动态提取 `VERSION`/`SOVERSION` 并用 `atomic.check_version_range` 校验兼容区间；大段静态宏与组件规则外置于 YAML，同家族共享 `_common.lua`（自动参与缓存哈希）。
4. **按需懒加载 `ctx.use(...)`**：严禁在文件顶层无条件请求仅在源码编译模式才需要的构建插件；非源码模式（`mode=apt|external|binary`）零拉取源码压缩包与编译器依赖。
5. **全产物 100% 可重定位且保留官方工程能力**：
   - 共享库必须保留完整 `VERSION` / `SOVERSION` 与符号版本脚本（如 `.ver`）；
   - RPATH 严格采用纯相对路径（Linux/BSD `$ORIGIN` 与 `$ORIGIN/../../<dep-slot>/lib`，macOS `@loader_path`），禁用 `CMAKE_INSTALL_RPATH_USE_LINK_PATH`；
   - `*Config.cmake` / `*Targets.cmake` 必须包含全局防重入守卫、`IMPORTED_SONAME` 与零绝对路径；
   - `.pc` 文件必须使用 `prefix=${pcfiledir}/../..` 与准确 `Requires:` 链；
   - 顶层伞包零重编译，仅组合下层原子模块并输出聚合导出，伞包 `dependencies` 保持为空 `[]`，全部子模块显式列于自身 `features.yaml`。
6. **交叉编译主客域严格分离**：构建期代码生成器（`llvm-tblgen`、`clang-tblgen`、`wayland-scanner`、`protoc`）和构建工具严格声明在 `build_dependencies`（恒定绑定宿主机画像）；运行期库声明在 `runtime_dependencies`（绑定目标机画像）。
7. **独立第三方库必须抽离为顶级 Port**：禁止在库内静态编入或私藏 `third_party/*` 副本，一律拆为独立顶级 Port 并通过依赖图复用；定向解压（`source.extract_paths`）控制大仓解压与配置耗时。
8. **真实 API `examples/` 覆盖**：
   - 每个原子子包与伞包示例必须调用该包真实核心 API 或工具能力并附带断言验证，仅声明该最小原子包本身；
   - C/C++ 原生库同目录覆盖 6 种原生入口：`build.lua`、`CMakeLists.txt`、`meson.build`、`BUILD.gn` + `.gn` + `gn/`（注意目录名必须为 `gn/`，避免与默认构建目录 `build/` 冲突）、`Makefile`、`build.sh`；
   - Python / CLI / 其他语言包提供该生态原生验证脚本与真实断言。
9. **谁的问题谁处理（Patch-for-Clang-First）**：导出缺陷、头文件缺失或跨平台编译问题必须在真正责任方 Port 或对应驱动插件中修复，绝不在微内核加特判补丁。

**权威尺度参考（详见 [ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md)）**：
- 单功能点精确拆解示范：`ports/pkgconf/`（`libpkgconf/*.c` 逐文件单职责原子）、`ports/xxhash--cyan4973/`（单文件 Patch 拆解 `xxh32`/`xxh64`/`xxh3`/`x86dispatch`）、`ports/libb2--blake2/`（逐算法拆解），以及 [ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md) §3 写死的 `zstd`（`hist`/`ddict`/`huf-decompress` 等全量功能点）与 `curl` 整改清单；
- **严禁虚假标榜**：凡仍存在粗粒度合桶（如 `zstd` 旧 `entropy`/`decompress`、`bzip2` 旧 `huffman`+`blocksort`、`curl` 旧 `containers`/`cfilters`/`vtls`、及尚未完成源码级功能点重拆的 `llvm-project`/`gcc`/`zig` 等），均按 [ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md) 逐家族彻底整改并经真机 `gcpkg install` 实编验收后方可标记合格。

---

## 5. 编译器策略与多轴 ABI 治理

详见 [TOOLCHAIN.md](TOOLCHAIN.md) 与 [ABI_AND_MIGRATION.md](ABI_AND_MIGRATION.md)：

1. **Clang + LLD 一等公民**：C/C++ 默认采用 `clang` + `ld.lld`，Rust / Haskell / Dlang 同步优先接线 LLD 链接器；能通过 Patch 支持 Clang 编译的库优先 Patch 支持 Clang。
2. **`gcc-only` 逃生舱与跨编译器静态混链门禁**：仅在存在 Fortran 代码或无法 Patch 的 GCC 专属扩展时使用 `compiler_policy: gcc-only`，并默认构建为共享库；强行将 `gcc-only` 静态库混链进 Clang 闭包时，由 Gate 1（构图期）与 Gate 2（ELF `.comment` 溯源）精准拦截并报 `E_COMPILER_STATIC_MIX`。
3. **动态多轴 ABI 与插件化耦合层级**：
   - 微内核（`lua/gcpkg/abi.lua`）仅提供零领域硬编码的纯通用偏序代数，具体轴（OS/Kernel、libc、C++ stdlib、CPU ISA、页大小、CUDA/SM 等）均由已安装插件动态注册；
   - 依赖按耦合深度在 `plugins/runtime/*` 与 `plugins/hw/*` 中分为 Store 自洽层 → libc 层 → 系统硬件库层 → 内核/闭源驱动层（如 `libcuda.so.1`，区分 `driver_binding: hard | dlopen-stub`）；
   - 严禁同一链接闭包混用不同 libc（如 `glibc` 与 `musl`，报 `E_LIBC_CONFLICT`）；纯 C ABI 库（`abi_surface: c`）在 `libc++` 与 `libstdc++` 之间共享槽位、零重复编译。
4. **OS 渠道边界声明与五重安全卸载门禁**：
   - 经由 `apt`/`dnf`/`pacman`/`brew`/`winget` 等系统包管理器安装的槽位自动标记 `scope = "system"`、`portable: false` 与精确安装前/后差集 `host_provenance`（区分 `referenced` / `installed_by_gcpkg` / `partial`）；
   - 默认 `gcpkg uninstall` 仅清理 Store 内部投影与元数据，绝不删除宿主机已有包或跟随软链触碰宿主文件；仅显式传 `--purge-host` 时经来源白名单、同 Store / 跨 Store 引用计数、OS 反向依赖与核心保护五道门禁后，交由对应已安装渠道插件安全卸载。

---

## 6. 分布式 Store、跨机迁移与安全沙箱规范

详见 [REMOTE_AND_EMBEDDED.md](REMOTE_AND_EMBEDDED.md) 与 [PLUGINS_AND_RUNTIME.md](PLUGINS_AND_RUNTIME.md)：

1. **三层解耦的跨机迁移与可插拔远程 Port 注册表**：
   - `plugins/store/*`（`local`、`ssh`、`websocket`、`adb`、`cas`）只负责纯传输；
   - `plugins/relocate/*`（`patchelf`、`text`、`codesign`）只负责纯本地前缀/二进制重定位与签名；
   - `plugins/registry/*`（`http` 客户端与自包含原生 C++ `http-server`）实现 `gcpkg-registry-v1` 远程索引查询与两阶段延迟物化（默认 HTTPS-only、逐文件 SHA-256、路径穿越与祖先校验、`scope_prefixes` 隔离与 `ctx.secret` 零凭据泄漏）；
   - `plugins/migrate` 组合编排 4 级最小介入状态机（`reuse-direct` → `rewrite-prefix` → `patchelf` → `rebuild`），确保 `installed-plugins.json` 永不跨机传输而在目标端本地重建。
2. **先安装后运行、全生命周期日志捕获与输入焦点路由**：
   - `gcpkg run` 严格校验槽位已安装（未安装报 `E_PORT_NOT_INSTALLED`，缺少 `share/gcpkg/run.lua` 报 `E_PORT_NOT_EXECUTABLE`）并仅暴露 `runtime_dependencies` 闭包；
   - 原生插件加载前执行全轴 ABI 校验，可选 `subprocess` / `sandboxed` 模式隔离运行，并通过带 PID 存活校验的 `.gcpkg/leases/<instance_id>.json` 防止被 `gcpkg gc` / `uninstall` 误回收；
   - 多 Port（本地 + 远端）运行全程持续排空所有 `stdout`/`stderr` 杜绝 64KB 管道死锁，支持带 nonce 的 `GCPKG_CTRL_V1` 控制帧、分端口与合并日志落盘轮转、单一所有者输入焦点路由、`kind="secret"` 零落盘与交互终端 `Ctrl+]` 实时切换焦点。
3. **项目锁文件与可复现构建**：
   - 项目与工作区通过 Schema-2 `gcpkg.lock` / `workspace.lock` 锁定精确版本、特性与槽位哈希，CI 与生产环境支持 `--frozen-lockfile` 零漂移复现。

---

## 7. 贡献前快速核对清单（9 道门禁）

提交任何 `Source/`、`lua/`、`plugins/`、`ports/` 或 `sys-ports/` 变更前，必须跑通 [ENGINEERING_AUDIT_STANDARD.md](ENGINEERING_AUDIT_STANDARD.md) 与 [FORMAL_VERIFICATION.md](FORMAL_VERIFICATION.md) 定义的全部 9 道自动化门禁与零副作用 `--formal-test`：

```bash
# 1. 静态规范、依赖声明、行为脚本与原子化策略校验
gcpkg check --ports ./plugins:./sys-ports:./ports
gcpkg graph ports/<your-port> --ports ./plugins:./sys-ports:./ports

# 2. 零副作用形式化验证（全模式 + 强制 formal_install + 10 类混沌故障矩阵）
gcpkg install --formal-test --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty \
  --ports ./plugins:./sys-ports:./ports \
  --all-modes --require-formal-hook --fault-matrix \
  ports/<your-port>

# 3. 仓库全量 CI 门禁（宿主隔离、原子粒度、端口验收、负面影响、无越权执行、形式化边界证明与合约单测）
python3 tests/test_host_isolation_audit.py
python3 tests/test_atomic_granularity_audit.py
python3 tests/test_port_acceptance_audit.py
python3 tests/test_negative_impact_gate.py
python3 tests/test_formal_no_exec_gate.py
python3 tests/formal_proofs/prove_all_boundaries.py
lua5.4 tests/test_microkernel_contracts.lua
lua5.4 tests/test_safety_and_audit.lua
```

- [ ] 所有静态元数据均位于 `.yaml`（`features.yaml`/`facts.yaml`/`atoms.yaml`/`platform_macros.yaml`），`.lua` 中**零静态值硬编码**；
- [ ] 具备完整主动行为脚本：`build.lua`（`resolve_inputs` + `build` + `formal_install`）与双契约 `use.lua`（`consume` + `activate`）或 `plugin.lua`（`init` + `formal_verify`）或 `run.lua`；
- [ ] 无未声明的构建/消费/运行依赖，无未注册的宿主机裸可执行调用，无 vendored 第三方副本；
- [ ] 原子子包严格符合 [ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md) 不可再分单功能点尺度（通过单概念检验、0 粗粒度合桶、100% 源码覆盖守恒、第三方依赖精准归属零乱放、无顶层大配置脚本调用、无 `post_install` 删除兄弟产物、无绝对路径残留），且通过真机 `gcpkg install` 实编与 API 断言；
- [ ] 共享库具备正确 `SONAME` 与纯相对 `$ORIGIN` / `@loader_path` RPATH，`.pc` 与 `*Config.cmake` 完整可重定位，通过 `--formal-test` 与全部 9 道门禁。
