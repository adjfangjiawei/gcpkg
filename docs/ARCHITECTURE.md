# 架构与工作原理

`gcpkg` 采用**极简 C++20 多 VM 微内核（13 文件）+ 25 文件纯 Lua 调度核心 + 三正交根目录（`plugins/`、`sys-ports/`、`ports/`）**的分层架构，统一支撑 C/C++ 及多语言包治理、功能点原子化多模块编译、跨平台交叉构建、项目/多仓库工作区依赖注入、可执行插件运行时（`gcpkg run`）、零副作用形式化验证（`--formal-test`）以及分布式跨机 Store 迁移。

---

## 1. 六层正交全景架构

```text
用户项目 / 多仓库工作区 / 命令行 / 可执行插件编排 (`gcpkg run`)
  gcpkg.yaml、gcpkg.lua、gcpkg.lock、workspace.yaml、workspace.lock
        |
        v
L5  分布式远程 Store、远程 Port 注册表与跨机迁移编排
    plugins/store/* (纯传输) ⟂ plugins/relocate/* (纯本地重定位) ⟂ plugins/registry/* (远程注册表/应用商城)
    -> plugins/migrate (组合编排)
        |
        v
L4  可执行插件运行时 & AI 无头 IDE 生态
    Store 自包含 gcpkg run · 多端口日志多路捕获 & 输入焦点路由 · subprocess/sandboxed 隔离 · plugins/{sandbox,io/pty,ipc/*,flash/*}
        |
        v
L3  解耦工具链驱动、离线构建系统与轻量原子化引擎
    plugins/toolchain/{drivers/*,c-toolchain,compdb,pkgconfig} + plugins/systems/* + plugins/recipe
        |
        v
L2  正交环境因子、源码获取与零穿透底座
    plugins/{binfmt,os,arch,runtime,hw,profiles,acquire,vcs,channels}
    + sys-ports/* (OS/驱动边界) + ports/{ca-certificates,tzdata,...} (可重定位数据 Port)
        |
        v
L1  三层身份（PlanNodeId → DerivationKey → OutputKey）· 三类正交边（build/consume/runtime）· 五闭包投影 · 动态多轴 ABI · @cap{traits} · 三值 when: · provider_stack
        |
        v
L0  极简 C++20 + Lua 5.4 微内核 (Source/Core/ 13 文件 + lua/ 25 文件)
    ├── C++ 仅暴露 7 组不可再分 OS/VM 原语（仅链接 liblua5.4 + libyaml-cpp）
    ├── 全时完整路径单文件可执行白名单（E_UNREGISTERED_EXECUTABLE）+ --formal-test 内核 Seccomp-BPF/JobObject 封禁
    ├── 封印 _ENV 沙箱 + --safe 安全守卫：所有 Port / Plugin 仅经权限门禁化的 ctx.* 访问外部能力
    └── 25 个平台与领域无关的 Lua 核心模块（含 formal/sim_env/safety/inspect）
```

---

## 2. C++20 极简微内核（`Source/Core/`）

`Source/Core/`（13 个源码/头文件）刻意维持最小依赖边界，仅链接 `liblua5.4` 与 `libyaml-cpp`（外加标准 C++ 运行时），不链接任何网络、归档、压缩或加解密第三方库，专注于高吞吐底层原语与隔离宿主：

| 原语组 | 暴露原语（`gcpkg.sys.*`）与源码文件 |
| :--- | :--- |
| **1. Lua 5.4 VM 与多核调度** | `Engine.cpp`、`Scheduler.h/.cpp`、`LuaValue.h/.cpp`：`loadchunk`、`loadchunk_env`（封印 `_ENV` 加载）、`parallel_exec`、`parallel_map`、`parallel_dag`、`scan_ports`（隔离 Worker VM 池自动设 `_G.GCPKG_WORKER_VM = true`） |
| **2. 原生模块加载宿主** | `Engine.cpp`、`PluginABI.h`：`load_plugin`、`plugin_abi`（`dlopen(RTLD_NOW \| RTLD_LOCAL)` / Win32 `LoadLibraryW`，只增不减 `gcpkg_plugin_api_t` **v1.2** 含 `host_ctx` + `gcpkg_rpc_v1` 含 `<symbol>_health` / `<symbol>_shutdown` + `lua_capi`；`PluginABI.h` 自动按 `<share>/include` → `<share>/Source/Core` 相对解析） |
| **3. 边界受限文件系统与锁** | `Engine.cpp`、`Process.cpp`：`read`、`read_head`、`write`、`append`、`mkdir`、`rm`（严格不跟随末端软链）、`copy`、`rename`、`chmod`、`size`、`mtime`、`stat`、`isdir`、`isfile`、`exists`、`is_symlink`、`listdir`（确定性排序）、`walk_files`、`realpath`、`symlink`（Win32 非管理员自动回退 hardlink/copy）、`lock_file` / `unlock_file`（POSIX `flock` / Win32 `LockFileEx`，含 `isInterrupted()` 与 inode 校验），全路径统一 UTF-8 |
| **4. 进程组、完整路径白名单、形式化隔离与非阻塞管道** | `Process.h/.cpp`、`Engine.cpp`：`exec`、`capture`（独立返回 `code, out, err`）、`spawn_bg`、`spawn_channel`、`channel_read`、`channel_write`、`channel_close`、`poll_channels(handles, timeout_ms, include_stdin)`、`stdin_isatty`、`stdin_read`、`stdout_write`、`stderr_write`、`poll_pid`、`pid_alive`、`stop_pid`、`register_allowed_exec` / `list_allowed_exec` / `list_observed_exec`；支持独立进程组（POSIX `setpgid` + `PR_SET_PDEATHSIG` / Win32 JobObject）、`clean_env = true`、空 `PATH` = 0 搜索目录、全时单文件完整路径白名单（未注册立即 `FATAL [E_UNREGISTERED_EXECUTABLE]` + `std::abort()`）、`--formal-test` 下内核 Seccomp-BPF / JobObject 子进程封禁及 `limits = { memory_mb, cpu_seconds, max_fds, max_pids }`（POSIX 下不修改共享 `STDIN_FILENO` 的 `O_NONBLOCK`） |
| **5. 时间与原子信号** | `Engine.cpp`、`Process.cpp`：`now`、`now_ms`、`sleep_ms`、`interrupted`（无 `SA_RESTART` 的 `SIGINT`/`SIGTERM` 捕获，零轮询即时唤醒并回收子进程组） |
| **6. 原始宿主引导事实** | `Engine.cpp`：`uname`（含 `sysname`/`release`/`version`/`machine`/`page_size`）、`os`、`arch`、`path_sep`、`nproc`、`pid`、`exe`、`share`、`lua_root`、`cwd`、`getenv`、`roots`、`add_root`、`log`、`set_verbose` |
| **7. 结构化编解码与校验** | `FastJson.h/.cpp`、`yaml-cpp` 桥接、`Sha256.h`：`yaml_parse`、`yaml_parse_file`、`json_encode`、`json_decode`、`sha256_str`、`sha256_file`（零外部依赖纯 C++ FIPS 180-4 SHA-256） |

---

## 3. 25 文件纯 Lua 微内核（`lua/`）

`lua/` 全部由平台与领域无关的纯逻辑组成，共 **25 个文件**（1 个入口 + 24 个 `lua/gcpkg/*.lua` 模块）：

| 文件 | 职责 |
| :--- | :--- |
| `lua/main.lua` | 运行时启动入口，初始化 Store 边界与命令分派 |
| `lua/gcpkg/cli.lua` | 通用 CLI 参数解析（含 `--formal-test`、`--safe`、多次 `--ports`、`--store`、`--control-store`、`--target`、`--provider`、`--pin`）、内置核心命令与已安装插件命令分派 |
| `lua/gcpkg/bus.lua` | 基于 Store 已安装清单的插件激活（`Installed-Only`）、`VisibilityClosure` 作用域隔离（`scope_id`）与命令/能力路由 |
| `lua/gcpkg/sandbox.lua` | 封印 `_ENV` 构造器（锁定字符串元表、剥离 `string.dump`）、`require` 白名单过滤、`load_chunk`、权限交集校验、只读/读写路径代理与日志凭据自动脱敏 |
| `lua/gcpkg/safety.lua` | 操作安全性验证器（全时硬拦截高危宿主路径读写/删改与未授权提权 `E_UNSAFE_OPERATION_BLOCKED`）与交互式 `--safe` 实时暂停审批（`E_SAFE_MODE_DENIED`） |
| `lua/gcpkg/formal.lua` | 通用 `--formal-test` 零副作用形式化验证引擎（适用于任意命令；零领域词汇硬编码；拓扑 `formal_install` + 真实 `plugin.lua` `formal_verify` + `use.lua` 双契约回放 + `--discover-all` + 10 类 `--fault-matrix`） |
| `lua/gcpkg/sim_env.lua` | 完备虚拟本地与多远端环境模拟器（`VirtualFS`、`VirtualRuntimeABI`、`VirtualHardware`、`VirtualPkgDB`、`VirtualStore`、`VirtualRemoteWorld`）与规范可哈希 `IntentLedger` |
| `lua/gcpkg/inspect.lua` | 全量多 Store 内省、结构树与审计引擎（`artifacts`、`info --full`、`tree`、`files`、`why`/`rdeps`、`diff`、`owns`、`explain`、`logs`、`audit`、`verify`） |
| `lua/gcpkg/port.lua` | 统一 Port 生命周期编排（十阶段单向身份流转、两阶段远程物化、多输出 `Artifact Commit` + 单调向前 `Operation Commit`、五道门安全卸载、GC 与完整性校验） |
| `lua/gcpkg/graph.lua` | 三层身份规划与三类正交边（`build`/`consume`/`runtime`）DAG、`graph.project` 五闭包投影、本地与 `@port-registry:<scheme>` 混合索引、多词元模糊搜索、`@cap{traits}` 求解、三值 `when:` 谓词、`provider_stack` 传递破环与菱形收敛 |
| `lua/gcpkg/features.lua` | `features.yaml` Schema v2 水合、`mode` 与 `groups:`/`implies:` 约束求解、三类依赖分节与 `outputs:` / `runtime_contracts:` / `stdin_mode` 校验 |
| `lua/gcpkg/version.lua` | 确定性 `natural` / `semver` 多段版本解析、版本区间匹配与 5 级确定性选择 |
| `lua/gcpkg/abi.lua` | 纯轴驱动的动态多轴 ABI 偏序比对与动态 `slot_key` 聚合引擎（零具体 OS/架构/ELF/RING 领域常量） |
| `lua/gcpkg/store.lua` | 不可变槽位路径计算、`canonical_encode_v1` 跨语言编码（5 组冻结 SHA-256 向量）、OS 文件锁、原子提交、symlink 安全清理、manifest / provenance / host-state / transactions 账本与线性化租约状态机 |
| `lua/gcpkg/plugins.lua` | 原生 `.so`/`.dll`/`.dylib` 插件编译期入库、加载前全轴 ABI + `ImmutableOutputRef` 校验、四档隔离（`in_process`/`subprocess`/`sandboxed`/`sandboxed_strict`）与派生索引 `installed-plugins.json` |
| `lua/gcpkg/runner.lua` | Store 自包含可执行 Port 编排器（零 `--ports` 启动、全生命周期多路日志捕获与轮转、`GCPKG_CTRL_V1` nonce 控制帧、单一所有者输入焦点路由与 `Ctrl+]` 交互切换、多 Store 远程分发） |
| `lua/gcpkg/config.lua` | 按 Store 隔离的 `--store` / `$GCPKG_STORE` / `config.yaml` 解析、`registries:`、`modes:`、`pins:` 与 `providers:` 读写 |
| `lua/gcpkg/exec.lua` | 受控子进程调用、`clean_env` 环境构造、C++20 单文件完整路径白名单登记、`ProcessLimits` 传递与敏感信息脱敏 |
| `lua/gcpkg/paths.lua` | 路径规范化、最近存在祖先 `realpath` 防 symlink 逃逸、写边界白名单与安全删链校验 |
| `lua/gcpkg/worker_init.lua` | C++ `Scheduler` 并行 Worker VM 最小引导模块，同步父 VM 写边界、安全策略与插件快照 |
| `lua/gcpkg/fs.lua` | 统一文件系统工具封装 |
| `lua/gcpkg/util.lua` | 通用表操作、字符串处理、深拷贝与辅助函数 |
| `lua/gcpkg/json.lua` | JSON 序列化/反序列化封装 |
| `lua/gcpkg/yaml.lua` | YAML 解析封装（沙箱内仅向插件暴露纯内存 `parse(text)`） |
| `lua/gcpkg/log.lua` | 结构化分级日志输出（`info` / `warn` / `error` / `debug`） |

---

## 4. 三个正交根目录

当前纯净活跃仓库共有 **678 个**标准 `schema: 2` 端口，按职责严格划分到三个平级根目录（均可通过多次 `--ports` 叠加私有仓库）：

| 根目录 | 活跃数量与定位 | 代表目录与示例 |
| :--- | :--- | :--- |
| **`plugins/`** | **110 个**纯 `gcpkg` 扩展插件（Lua 逻辑或小型原生 `.so` 桥接，不含上游第三方软件源码，零静态数据硬编码于 `.lua`） | **环境六维因子**：`binfmt/{elf,macho,pe,wasm}`、`os/{linux,macos,windows,freebsd,android}`、`arch/{x86_64,aarch64,armv7,riscv64,ppc64,ppc64le,loongarch64,wasm32}`、`runtime/{glibc,musl,bionic,freebsd-libc,darwin-libsystem,ucrt,msvcrt,libc++,libstdc++,msvc-stl}`、`hw/{cuda,rocm,vulkan,metal}`、`profiles/compose`<br>**源码获取与版本控制**：`acquire/{source-acquire,libcurl,libarchive,curl-http,gnu-tar,7zip-archive,gnu-patch,http-tar,sha256-core,sha256sum,proxy}`、`vcs/{git,hg,svn}`<br>**安装渠道**：`channels/{apt,dnf,pacman,apk,zypper,pkg,brew,macports,nix,winget,scoop,choco,system,external,pkgconfig,vcpkg,conan}`<br>**工具链、策略与构建系统**：`toolchain/{c-toolchain,compdb,intercept,pkgconfig,drivers/{clang,gcc,msvc,zig}}`、`policy/atomic`、`systems/{cc,make,autotools,cmake,ninja,meson,gn,cargo,zig,go,npm,python,cabal,dune,dub,fpm,asdf}`、`recipe`<br>**工作区、迁移、远程注册表与运行时**：`workspace`、`store/{local,ssh,websocket,adb,cas}`、`registry/{http,http-server}`、`relocate/{patchelf,text,codesign}`、`migrate`、`sandbox/linux-bwrap`、`io/pty`、`ipc/blob`、`flash/openocd`、`runtime-hooks/xdg-session`、`adhoc` |
| **`sys-ports/`** | **10 个**活跃 OS 包管理器 CLI 薄封装（及按需扩展的 OS/内核/硬件驱动边界端口） | `sys-ports/{apt,dnf,pacman,apk,zypper,pkg,brew,winget,scoop,choco}-cli` |
| **`ports/`** | **1824 个**活跃上游软件功能点原子端口（23 个核心家族，其中 17 个已按 `ports/curl` 尺度完成代码行级原子化真机验收，见 [PORTS.md](PORTS.md) §4） | `ports/llvm-project/*`（23.1.7，141 端口，含官方 `apt-llvm`）、`ports/7zip--ip7zip/*`（26.06，378 端口）、`ports/gcc--gnu/*`（16.2.0，57 端口）、`ports/winsdk--microsoft/*`（10.0.28000.3231，56 端口）、`ports/zig--ziglang/*`（0.17.1，52 端口）、`ports/tar--gnu/*`（1.35，290 端口）、`ports/msvc--microsoft/*`（19.44.35230，50 端口）、`ports/curl/*`（123 端口标杆）、`ports/pkgconf/*`（27 端口） |

每个 Port/Plugin 目录均严守**数据与行为彻底分离**：
- **静态真源（`.yaml`）**：`features.yaml`、`facts.yaml`、`atoms.yaml`、`platform_macros.yaml`（所有版本号、URL、SHA-256、依赖 ID、宏表、渠道映射均置于 YAML）；
- **主动行为脚本（`.lua`，零静态值硬编码）**：`build.lua`（含 `resolve_inputs`、`build`、`formal_install`）+ `use.lua`（双契约 `consume` + `activate`）或 `plugin.lua`（含 `init` + `formal_verify`）或 `run.lua`。

---

## 5. 三层身份、正交边、能力解析与严格作用域隔离

### 5.1 三层身份与五闭包投影代数

为消除规划身份、构建输入与输出内容混淆，微内核采用单向 10 阶段流转的**三层身份模型**（全部哈希基于跨语言确定性 `canonical_encode_v1`）：

1. **L1 `PlanNodeId`（规划身份）**：`H("gcpkg.plan.v1", { definition_ref, port_id, resolved_version, request_variant_hash, effective_artifact_profile })`，用于 Phase A 纯静态求解与菱形收敛；
2. **L2 `DerivationKey` → `OutputKey`（构建输入与物理槽位主键）**：仅纳入外部已物化依赖的 `ImmutableOutputRef`、有效参数、配方摘要与目标 ABI 约束（不含无关兄弟覆写或内容锁定的 `cache_impact: transport` 传输层切换），每个可选多输出（`outputs: ["runtime", "development", ...]`）独立成槽；
3. **L3 三元完整性 `(DerivationDigest, ContentDigest, ManifestDigest)`**：所有不可变运行引用强制携带 `ImmutableOutputRef`，同 `OutputKey` 出现不同内容摘要立即触发 `E_ARTIFACT_CONTENT_CONFLICT`。

依赖边严格区分三类正交语义（禁止旧式裸 `dependencies:`/`requires:` 简写），并由单一通用投影原语 `graph.project(graph, roots, policy)` 统一投射出 **5 类闭包**（`RuntimeClosure`、`DevelopmentClosure`、`DeployClosure`、`RetentionClosure`、`InspectionClosure`）：
- **`build_dependencies`**：默认绑定宿主机 `host_profile`，仅供编译、代码生成（如 `llvm-tblgen`、`protoc`）与打包，绝不进入下游部署闭包；
- **`consume_dependencies`**：下游开发消费所需（头文件、静态库、编译宏），受开发 GC 保护，构建发布期自动将其传递运行依赖固化进目标输出 `runtime_deps`，不随 `DeployClosure` 搬运；
- **`runtime_dependencies`**：绑定目标平台 `target_profile`，决定最终运行闭包与跨机部署集合；不可替代宿主硬件驱动通过 **`runtime_contracts:`** 延迟到目标机本机落盘 `HostBinding`。

### 5.2 参数化能力契约与传递自举破环

- 端口既可直接声明具体 Port ID，也可声明抽象能力契约（如 `@cap{traits}`，示例 `@http`、`@container:tar`、`@compress:xz`、`@c-compiler`、`@c-driver`、`@port-registry:https`、`@pdf{render_png, text_bbox}`）。
- 能力提供者按节点 `provider_overrides`、`provider_stack`、CLI `--provider`、项目/Store `config.yaml` 与默认优先级解析；`when:` / `host_when:` 使用通用纯数据特征谓词按目标/宿主画像自动裁剪分支。
- **传递自举破环（`provider_stack`）**：当某工具被选为某能力的提供者且声明了 `stage0_fallback`（例如源码构建 `ports/curl` 需要 `@http`）时，DFS 展开其子树期间将该能力压入 `provider_stack`，子树内的传递构建依赖自动回退至 Stage-0 提供者（如 `plugins/acquire/libcurl` 或外部引导通道），天然消除循环依赖。

### 5.3 封印 `_ENV` 沙箱与包级作用域隔离

- 微内核启动后将原始底层原语收拢至内核私有引用，所有 `build.lua`、`plugin.lua`、`use.lua`、`run.lua` 均在全新封印的 `_ENV` 中执行：
  - 仅允许 `require` 纯无状态工具模块（`gcpkg.util`、`gcpkg.json`、`gcpkg.version`、`gcpkg.log`、`gcpkg.abi` 及纯内存 `gcpkg.yaml.parse`）；
  - 文件系统、进程执行、依赖查询与插件调用全部经由当前节点的 `ctx` / `scope` 句柄完成，受读写路径白名单和 `ProcessLimits` 约束。
- **按 Port 严格作用域（`scope(P)`）**：端口 `P` 仅能访问自身声明依赖闭包内精确锁定的 `manifest.key`；尝试调用未声明插件时微内核直接拦截并抛出 `E_UNDECLARED_PLUGIN_DEPENDENCY`。
- **包级隔离投影（Package-Scoped Shadow Projection）**：经由 `external` / `system` 渠道接入的宿主工具或系统库，会通过仅包含该包显式清单文件的隔离投影目录暴露给构建环境，配合 `clean_env = true` 防止宿主机 `/usr/bin`、`/usr/include`、`/usr/lib` 意外穿透。

---

## 6. Store 物理布局与原子提交

每个已安装的 Port 变体落盘在输入寻址的不可变槽位中，同一 Store 内允许任意多版本、多特性、多 ABI 与多依赖变体永久共存（不设全局可变 `<store>/bin/`）：

```text
<store>/
├── cache/                       # 按 SHA-256 去重共享的下载缓存（大仓多子包共享一份源码包）
│   └── registries/              # 远程 @port-registry:<scheme> 缓存与规范祖先物化树（可用 gc --registry-cache 清理）
├── src/<output_key>/            # 按槽位隔离的定向解压源码目录（路径稳定，便于 clangd 跳转）
├── build/<output_key>/          # out-of-tree 构建目录与构建私有工具包装器
├── pkg/<output_key>/            # 不可变安装前缀（bin/、lib/、include/、lib/cmake/、lib/pkgconfig/）
│   └── share/gcpkg/             # 不可变行为脚本快照（run.lua / use.lua / plugin.lua，支持零 --ports 自包含运行）
├── manifest/<output_key>.json   # 不可变唯一权威产物清单（版本、ABI、build/consume/runtime_deps、host_provenance、rel_path、三元摘要）
├── instances/<instance_id>/     # gcpkg run 每次运行分配的隔离临时工作目录（ctx.instance_dir，退出自动清理）
├── compdb/<output_key>.json     # 该槽位的编译数据库片段（由 compdb 插件维护）
├── logs/
│   ├── <output_key>.log         # 完整构建日志（含 [gcpkg:tool] 与 [gcpkg:exec] 溯源，凭据已脱敏）
│   └── run-<run_id>/            # gcpkg run 每次运行的持久化日志（<alias>.out.log / <alias>.err.log / combined.log）
└── .gcpkg/
    ├── config.yaml              # Store 级隔离配置（providers / modes / pins / registries）
    ├── store-active.yaml        # 顶层 CLI 与活跃能力槽位锁定（gcpkg store use / pin）
    ├── transactions/<tx_id>.json # 两层单调向前恢复事务日志（Operation Commit）
    ├── provenance/<deriv>/<id>.json # 只追加真实构建溯源账本（缓存命中绝不伪造）
    ├── host-state/<output_key>.json # 可变宿主绑定演进账本（--force/rebind 不篡改不可变 manifest）
    ├── bindings/<host_id>.json  # 目标机本机延迟宿主契约绑定（runtime_contracts:）
    ├── locks/<output_key>.lock  # 稳定跨平台 OS 建议锁（常规卸载/GC 绝不删除，防 POSIX inode 分裂竞态）
    ├── leases/<instance_id>.json # gcpkg run 线性化活跃租约（--force 亦不可绕过）
    ├── incoming/                # 跨机迁移叶优先接收暂存区
    └── installed-plugins.json   # 按 by_key[outputKey] 索引的本地派生缓存（不参与跨机传输）
```

**原子提交流程**：
1. 获取 `.gcpkg/locks/<slot_key>.lock` 排他锁；
2. 构建产物全部安装到同文件系统临时目录 `<store>/pkg/.stage-<slot_key>-<pid>/`；
3. 完成 RPATH / 相对路径校验与原生插件元数据登记；
4. 原子 `rename` 切换至 `<store>/pkg/<slot_key>/` 并写入 `manifest/<slot_key>.json`；
5. 若任一步骤中断或失败，清理临时 `.stage-*` 目录，绝不在 `pkg/` 留下半成品。

---

## 7. 命令路由、依赖注入与可执行运行

### 7.1 微内核原生命令与插件命令

- **空 Store 即开即用的微内核原生命令**：
  `install`、`uninstall`、`audit`、`search`、`list`、`artifacts`、`info`、`tree`、`files`、`why` / `rdeps`、`diff`、`owns`、`explain`、`logs`、`ports`、`graph`、`features`、`versions`、`check`、`run`、`store`（`show|set|unset|use|pin|status|pins|diff`）、`config`（`show|get|set|provider|mode|pin`）、`gc`、`verify`、`help`（以及适用于任意命令的全局标志 **`--formal-test`** 与交互式 **`--safe`**）。
- **安装对应插件后解锁的领域命令**（未安装时返回 `E_COMMAND_NOT_INSTALLED` 并提示需安装的插件 ID）：
  - `plugins/workspace` → `build`、`new`、`init`、`add`、`remove`、`set`、`inject`、`port`、`workspace`、`sync`、`update`、`status`、`tree`
  - `plugins/toolchain/c-toolchain` → `toolchain`、`triplet`、`compdb`、`doctor`
  - `plugins/policy/atomic` → `gcpkg check --policy atomic` 原子化策略门禁
  - `plugins/relocate` → `relocate`
  - `plugins/migrate` → `migrate`、`migrate-info`
  - `plugins/acquire/proxy` → `proxy`
  - `plugins/registry/http` → `registry`

### 7.2 编译数据库、依赖注入与可执行编排

- **多构建系统依赖注入**：安装 `plugins/workspace` 后，`gcpkg inject` 与 `gcpkg workspace build` 在项目 `.gcpkg/inject/` 下生成同一依赖视图的多种原生格式（CMake、Meson、GN、Makefile、Shell env、pkg-config、JSON 与 Conan）。详见 [DEPENDENCY_INJECTION.md](DEPENDENCY_INJECTION.md)。
- **统一编译数据库**：`plugins/toolchain/compdb` 汇总 CMake / Meson / GN / Ninja 与各依赖槽位的 `compdb/*.json`，归一化并合并输出项目根 `compile_commands.json` 供 `clangd` 使用。详见 [TOOLCHAIN.md](TOOLCHAIN.md)。
- **Store 自包含插件运行时**：安装可执行 Port 时自动将行为脚本快照固化至 `<store>/pkg/<slot_key>/share/gcpkg/{run.lua,use.lua}`，`gcpkg run` 严格按 `runtime_dependencies` 闭包与全轴 ABI 门禁加载原生 `.so` 插件并编排 `service`/`task` 拓扑，脱离源码仓库亦可直接运行。详见 [PLUGINS_AND_RUNTIME.md](PLUGINS_AND_RUNTIME.md)。

## 8. 聚合伞包的代码生成机制（`flattenable_registry` 与 glue 专有源）

原子化家族中，上游若维护**全局静态注册表**（如 Skia 的 flattenable 工厂注册），按行级原子拆分后注册点会散落进各叶子原子，聚合库必须把注册信号重新收拢。`schema: 2` 为此提供两类声明机制（`ports/skia--google/atoms.yaml` 为首个完整实践）：

- **`flattenable_registry:`（生成注册 TU）**：声明注册钩子（如 `SkFlattenable::InitializeFlattenablesIfNeeded`）与需要静态注册的原子集合，`_common.lua` 在聚合 `libskia` 的 staging 期生成一个注册翻译单元（`gcpkg_skia_global_init.o`，调用 `PrivateInitializer::InitEffects/InitImageFilters` 等初始化入口）编入聚合归档。该 TU 是聚合包的**声明产物**，不属任何叶子原子——与上游未拆分构建做符号对照时，差集中恰为这 2 个生成符号，属预期且可解释。
- **`glue_sources:`（glue 专有源）**：只编入聚合、不属任何功能原子的粘合源（如 `SkPngEncoder::Encode`/`RegisterFlattenablesIfNeeded` 这类跨模块编排体）。符号对照中出现在"未拆分 − 原子并集"差集内的此类符号 = glue 专有，按声明闭包属正常机制。

**依赖双真源约定**（含环家族强制）：`atoms.yaml` 的 `atom_deps` 记录**全推导闭包**（如实保留环，供边界审计）；`features.yaml` 的 `consume` 只放 DFS 破反边后的 DAG（planner 无环约束）。`tools/verify/nmcheck.py` 按此双真源口径审计（环只查 consume、边越界只查 atom_deps）。详见 [PORTS.md](PORTS.md) §4 与 [tools/verify/README.md](../tools/verify/README.md)。
