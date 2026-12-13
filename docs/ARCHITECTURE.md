# 架构与工作原理

`gcpkg` 采用**极简 C++20 多 VM 微内核 + 21 文件纯 Lua 调度核心 + 三正交根目录（`plugins/`、`sys-ports/`、`ports/`）**的分层架构，统一支撑 C/C++ 及多语言包治理、原子化多模块编译、跨平台交叉构建、项目/多仓库工作区依赖注入、可执行插件运行时（`gcpkg run`）以及分布式跨机 Store 迁移。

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
L1  纯图论四元组 DAG · 动态多轴 ABI · 参数化 @cap{traits} · when: 谓词 · provider_stack
        |
        v
L0  极简 C++20 + Lua 5.4 微内核 (Source/Core/ + lua/)
    ├── C++ 仅暴露 7 组不可再分 OS/VM 原语（仅链接 liblua5.4 + libyaml-cpp）
    ├── 封印 _ENV 沙箱：所有 Port / Plugin 仅经权限门禁化的 ctx.* 访问外部能力
    └── 21 个平台与领域无关的 Lua 核心模块
```

---

## 2. C++20 极简微内核（`Source/Core/`）

`Source/Core/`（13 个源码/头文件）刻意维持最小依赖边界，仅链接 `liblua5.4` 与 `libyaml-cpp`（外加标准 C++ 运行时），不链接任何网络、归档、压缩或加解密第三方库，专注于高吞吐底层原语与隔离宿主：

| 原语组 | 暴露原语（`gcpkg.sys.*`）与源码文件 |
| :--- | :--- |
| **1. Lua 5.4 VM 与多核调度** | `Engine.cpp`、`Scheduler.h/.cpp`、`LuaValue.h/.cpp`：`loadchunk`、`loadchunk_env`（封印 `_ENV` 加载）、`parallel_exec`、`parallel_map`、`parallel_dag`、`scan_ports`（隔离 Worker VM 池自动设 `_G.GCPKG_WORKER_VM = true`） |
| **2. 原生模块加载宿主** | `Engine.cpp`、`PluginABI.h`：`load_plugin`、`plugin_abi`（`dlopen(RTLD_NOW \| RTLD_LOCAL)` / Win32 `LoadLibraryW`，只增不减 `gcpkg_plugin_api_t` v1.1 + `gcpkg_rpc_v1` 含 `<symbol>_health` / `<symbol>_shutdown` + `lua_capi`；`PluginABI.h` 自动按 `<share>/include` → `<share>/Source/Core` 相对解析） |
| **3. 边界受限文件系统与锁** | `Engine.cpp`、`Process.cpp`：`read`、`read_head`、`write`、`append`、`mkdir`、`rm`、`copy`、`rename`、`chmod`、`size`、`mtime`、`isdir`、`isfile`、`exists`、`is_symlink`、`listdir`、`walk_files`、`realpath`、`symlink`（Win32 非管理员自动回退 hardlink/copy）、`lock_file` / `unlock_file`（POSIX `flock` / Win32 `LockFileEx`），全路径统一 UTF-8 |
| **4. 进程组、资源限额与非阻塞管道** | `Process.h/.cpp`、`Engine.cpp`：`exec`、`capture`（独立返回 `code, out, err`）、`spawn_bg`、`spawn_channel`、`channel_read`、`channel_write`、`channel_close`、`poll_channels(handles, timeout_ms, include_stdin)`、`stdin_isatty`、`stdin_read`、`stdout_write`、`stderr_write`、`poll_pid`、`pid_alive`、`stop_pid`；支持独立进程组（POSIX `setpgid` + `PR_SET_PDEATHSIG` / Win32 JobObject）、`clean_env = true`、以及 `limits = { memory_mb, cpu_seconds, max_fds, max_pids }`（POSIX 下不修改共享 `STDIN_FILENO` 的 `O_NONBLOCK`） |
| **5. 时间与原子信号** | `Engine.cpp`、`Process.cpp`：`now`、`now_ms`、`sleep_ms`、`interrupted`（无 `SA_RESTART` 的 `SIGINT`/`SIGTERM` 捕获，零轮询即时唤醒并回收子进程组） |
| **6. 原始宿主引导事实** | `Engine.cpp`：`uname`（含 `sysname`/`release`/`version`/`machine`/`page_size`）、`os`、`arch`、`path_sep`、`nproc`、`pid`、`exe`、`share`、`lua_root`、`cwd`、`getenv`、`roots`、`add_root`、`log`、`set_verbose` |
| **7. 结构化编解码与校验** | `FastJson.h/.cpp`、`yaml-cpp` 桥接、`Sha256.h`：`yaml_parse`、`yaml_parse_file`、`json_encode`、`json_decode`、`sha256_str`、`sha256_file`（零外部依赖纯 C++ FIPS 180-4 SHA-256） |

---

## 3. 21 文件纯 Lua 微内核（`lua/`）

`lua/` 全部由平台与领域无关的纯逻辑组成，共 **21 个文件**（1 个入口 + 20 个 `lua/gcpkg/*.lua` 模块）：

| 文件 | 职责 |
| :--- | :--- |
| `lua/main.lua` | 运行时启动入口，初始化 Store 边界与命令分派 |
| `lua/gcpkg/cli.lua` | 通用 CLI 参数解析（含多次 `--ports`、`--store`、`--control-store`、`--target`、`--provider`）、内置核心命令与已安装插件命令分派 |
| `lua/gcpkg/bus.lua` | 基于 Store 已安装清单的插件激活、作用域服务注册（`scope_id` 隔离）与命令/能力路由 |
| `lua/gcpkg/sandbox.lua` | 封印 `_ENV` 构造器、`require` 白名单过滤、只读/读写路径代理（`fs` 代理）与日志凭据自动脱敏 |
| `lua/gcpkg/port.lua` | 统一 Port 生命周期编排（规划、两阶段远程物化、依赖投影、构建执行、staging 原子提交、manifest 落盘、五道门安全卸载、GC 与完整性校验） |
| `lua/gcpkg/graph.lua` | 四元组 DAG 构图、本地与 `@port-registry:<scheme>` 混合索引、多词元模糊搜索、`@cap{traits}` 能力求解、`when:` 谓词求值、`provider_stack` 传递破环、菱形特性收敛与拓扑排序 |
| `lua/gcpkg/features.lua` | `features.yaml` 水合、`mode` 与 `groups:`/`implies:` 约束求解、`dependencies` / `build_dependencies` / `runtime_dependencies` 解析与 `stdin_mode` 校验 |
| `lua/gcpkg/version.lua` | 确定性多段版本解析、版本范围（`>=` / `..` / `^` / `~`）匹配与候选版本排序 |
| `lua/gcpkg/abi.lua` | 纯轴驱动的动态多轴 ABI 偏序比对与动态 `slot_key` 聚合引擎（零具体 OS/架构/ELF/RING 领域常量） |
| `lua/gcpkg/store.lua` | 不可变槽位路径计算、OS 文件锁获取、`.stage-<key>-<pid>` 原子提交、symlink 安全卸载清理、manifest 读写、`store-active.yaml` 与带 PID 存活检测的租约管理 |
| `lua/gcpkg/plugins.lua` | 原生 `.so`/`.dll`/`.dylib` 插件编译期入库、加载前全轴 ABI 校验、Lua 导出白名单绑定、进程内/子进程 RPC 宿主与派生索引 `installed-plugins.json` |
| `lua/gcpkg/runner.lua` | Store 自包含可执行 Port 编排器（零 `--ports` 启动、全生命周期多路日志捕获与轮转、`GCPKG_CTRL_V1` nonce 控制帧、单一所有者输入焦点路由与 `Ctrl+]` 交互切换、多 Store 远程分发） |
| `lua/gcpkg/config.lua` | `--store` / `$GCPKG_STORE` / 用户配置优先级解析、`registries:` 远程注册表配置与通用 provider 配置读写 |
| `lua/gcpkg/exec.lua` | 受控子进程调用、`clean_env` 环境构造、`ProcessLimits` 传递、工具路径溯源日志（`[gcpkg:tool]` / `[gcpkg:exec]`）与敏感信息脱敏 |
| `lua/gcpkg/paths.lua` | 路径规范化、写边界白名单沙箱与符号链接越界拦截 |
| `lua/gcpkg/worker_init.lua` | C++ `Scheduler` 并行 Worker VM 最小引导模块，同步父 VM 写边界并强制隔离状态 |
| `lua/gcpkg/fs.lua` | 统一文件系统工具封装 |
| `lua/gcpkg/util.lua` | 通用表操作、字符串处理、深拷贝与辅助函数 |
| `lua/gcpkg/json.lua` | JSON 序列化/反序列化封装 |
| `lua/gcpkg/yaml.lua` | YAML 解析封装（沙箱内仅向插件暴露纯内存 `parse(text)`） |
| `lua/gcpkg/log.lua` | 结构化分级日志输出（`info` / `warn` / `error` / `debug`） |

---

## 4. 三个正交根目录

全部 1,715 个端口按职责严格划分到三个平级且共享统一解析机制的根目录（均可通过多次 `--ports` 叠加私有仓库）：

| 根目录 | 数量与定位 | 典型目录与示例 |
| :--- | :--- | :--- |
| **`plugins/`** | **106 个**纯 `gcpkg` 扩展插件（Lua 逻辑或小型原生 `.so` 桥接，不含上游第三方软件源码） | **环境六维因子**：`binfmt/{elf,macho,pe,wasm}`、`os/{linux,macos,windows,freebsd,android}`、`arch/{x86_64,aarch64,armv7,riscv64,ppc64,ppc64le,loongarch64,wasm32}`、`runtime/{glibc,musl,bionic,freebsd-libc,darwin-libsystem,ucrt,msvcrt,libc++,libstdc++,msvc-stl}`、`hw/{cuda,rocm,vulkan,metal}`、`profiles/compose`<br>**源码获取与版本控制**：`acquire/{source-acquire,libcurl,libarchive,curl-http,gnu-tar,7zip-archive,gnu-patch,http-tar,sha256-core,sha256sum,proxy}`、`vcs/{git,hg,svn}`<br>**安装渠道**：`channels/{apt,dnf,pacman,apk,zypper,pkg,brew,macports,nix,winget,scoop,choco,system,external,pkgconfig,vcpkg,conan}`<br>**工具链与构建系统**：`toolchain/{c-toolchain,compdb,pkgconfig,drivers/{clang,gcc,msvc,zig}}`、`systems/{cc,make,autotools,cmake,ninja,meson,gn,cargo,zig,go,npm,python,cabal,dune,dub,fpm,asdf}`、`recipe`<br>**工作区、迁移、远程注册表与运行时**：`workspace`、`store/{local,ssh,websocket,adb,cas}`、`registry/{http,http-server}`、`relocate/{patchelf,text,codesign}`、`migrate`、`sandbox/linux-bwrap`、`io/pty`、`ipc/blob`、`flash/openocd`、`runtime-hooks/xdg-session`、`adhoc` |
| **`sys-ports/`** | **115 个** OS / 内核 / 硬件 / 驱动边界库与 OS 包管理器 CLI 薄封装 | `sys-ports/glibc`、`sys-ports/nvidia-driver`、`sys-ports/util-linux/*`、`sys-ports/ncurses--gnu/*`、`sys-ports/wayland--freedesktop/*`、`sys-ports/libnl--thom311/*`、`sys-ports/elfutils--sourceware/*`、`sys-ports/apt-cli`、`sys-ports/sudo-cli` |
| **`ports/`** | **1,494 个**上游软件本体与可重定位数据 Port | 编译器与构建工具：`ports/llvm-project/*`（23.1.7 原子家族）、`ports/gcc--gnu`、`ports/zig--ziglang`、`ports/cmake--kitware`、`ports/ninja--ninja-build`、`ports/pkgconf/*`、`ports/openssh--openssh`、`ports/git--git`、`ports/curl`<br>原子库标杆：`ports/abseil/*`、`ports/ffmpeg/*`、`ports/openssl/*`<br>可重定位数据：`ports/ca-certificates`、`ports/tzdata`、`ports/noto-fonts`、`ports/fontconfig-data`、`ports/icu-data` |

每个 Port/Plugin 目录均具备清晰分工：
- **静态真源**：`features.yaml`（以及按需拆分的 `facts.yaml` / `platform_macros.yaml`）；
- **主动行为脚本**：`build.lua`（构建/安装）+ `use.lua`（向下游注入环境/链接参数）或 `plugin.lua`（注册服务/命令/驱动）或 `run.lua`（可执行插件运行入口）。

---

## 5. 四元组 DAG、能力解析与严格作用域隔离

### 5.1 DAG 节点唯一主键与双域分离

依赖图中的每一个节点由确定性**四元组**唯一标识：

```text
NodeKey = (port_id, resolved_version, mode_and_feature_hash, target_profile_id)
```

- **构建期依赖（`build_dependencies`）**恒定绑定宿主机 `host_profile_id`，仅供编译、代码生成（如 `llvm-tblgen`、`protoc`、`wayland-scanner`）和打包阶段使用，绝不泄漏到下游运行期闭包。
- **运行期依赖（`runtime_dependencies`）**绑定目标平台 `target_profile_id`，决定最终产物的动态链接闭包、运行期环境变量与跨机迁移集合。
- **菱形依赖收敛**：当多个上游同时依赖同一库的不同特性集时，求解器按依赖图合并特性请求并收敛到单一满足约束的变体，避免重复构建与符号冲突。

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
│   └── registry/                # 远程 @port-registry:<scheme> 缓存与规范祖先物化树（可用 gc --registry-cache 清理）
├── src/<slot_key>/              # 按槽位隔离的定向解压源码目录（路径稳定，便于 clangd 跳转）
├── build/<slot_key>/            # out-of-tree 构建目录与构建私有工具包装器
├── pkg/<slot_key>/              # 不可变安装前缀（bin/、lib/、include/、lib/cmake/、lib/pkgconfig/）
│   └── share/gcpkg/             # 不可变行为脚本快照（run.lua / use.lua / plugin.lua，支持零 --ports 自包含运行）
├── manifest/<slot_key>.json     # 唯一权威产物清单（版本、ABI、build_deps、runtime_deps、host_provenance、rel_path、校验和）
├── instances/<instance_id>/     # gcpkg run 每次运行分配的隔离临时工作目录（ctx.instance_dir，退出自动清理）
├── compdb/<slot_key>.json       # 该槽位的编译数据库片段
├── logs/
│   ├── <slot_key>.log           # 完整构建日志（含 [gcpkg:tool] 与 [gcpkg:exec] 溯源，凭据已脱敏）
│   └── run-<run_id>/            # gcpkg run 每次运行的持久化日志（<alias>.out.log / <alias>.err.log / combined.log）
└── .gcpkg/
    ├── config.yaml              # Store 级配置与默认能力提供者覆盖
    ├── store-active.yaml        # 顶层 CLI 与活跃能力槽位锁定（gcpkg store use / pin）
    ├── locks/<slot_key>.lock    # 跨平台 OS 建议锁（POSIX flock / Win32 LockFileEx）
    ├── leases/<instance_id>.json # gcpkg run 活跃进程租约（受 gcpkg gc 保护，防运行中被回收）
    ├── incoming/                # 跨机迁移接收暂存区
    └── installed-plugins.json   # 按 by_key[manifestKey] 索引的本地派生缓存（不参与跨机传输）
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
  `install`、`uninstall`、`search`、`list`、`info`、`ports`、`graph`、`features`、`versions`、`check`、`run`、`store`、`config`、`gc`、`verify`、`help`。
- **安装对应插件后解锁的领域命令**（未安装时返回 `E_COMMAND_NOT_INSTALLED` 并提示需安装的插件 ID）：
  - `plugins/workspace` → `build`、`new`、`init`、`add`、`remove`、`set`、`inject`、`port`、`workspace`、`sync`、`update`、`status`、`tree`
  - `plugins/toolchain/c-toolchain` → `toolchain`、`triplet`、`compdb`、`doctor`
  - `plugins/relocate` → `relocate`
  - `plugins/migrate` → `migrate`、`migrate-info`
  - `plugins/acquire/proxy` → `proxy`
  - `plugins/registry/http` → `registry`

### 7.2 编译数据库、依赖注入与可执行编排

- **多构建系统依赖注入**：安装 `plugins/workspace` 后，`gcpkg inject` 与 `gcpkg workspace build` 在项目 `.gcpkg/inject/` 下生成同一依赖视图的多种原生格式（CMake、Meson、GN、Makefile、Shell env、pkg-config、JSON 与 Conan）。详见 [DEPENDENCY_INJECTION.md](DEPENDENCY_INJECTION.md)。
- **统一编译数据库**：`plugins/toolchain/compdb` 汇总 CMake / Meson / GN / Ninja 与各依赖槽位的 `compdb/*.json`，归一化并合并输出项目根 `compile_commands.json` 供 `clangd` 使用。详见 [TOOLCHAIN.md](TOOLCHAIN.md)。
- **Store 自包含插件运行时**：安装可执行 Port 时自动将行为脚本快照固化至 `<store>/pkg/<slot_key>/share/gcpkg/{run.lua,use.lua}`，`gcpkg run` 严格按 `runtime_dependencies` 闭包与全轴 ABI 门禁加载原生 `.so` 插件并编排 `service`/`task` 拓扑，脱离源码仓库亦可直接运行。详见 [PLUGINS_AND_RUNTIME.md](PLUGINS_AND_RUNTIME.md)。
