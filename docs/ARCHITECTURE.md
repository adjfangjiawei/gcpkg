# 架构与工作原理

`gcpkg` 采用**极简 C++20 多 VM 运行时 + 17 文件纯 Lua 微内核 + 7 类 `core-ports/` 插件层**的三层架构，向上统一支撑项目/工作区、依赖与 Store 治理、构建与注入、可执行插件编排（`gcpkg run`）以及统一编译数据库：

```text
用户项目 / 多仓库工作区 / 可执行插件编排 (`gcpkg run`)
  gcpkg.yaml、gcpkg.lua、gcpkg.lock、workspace.yaml、workspace.lock
        |
        v
core-ports/ 插件层（7 类自描述端口，零集中孤立注册表）
  platforms/  plugins/  channels/  systems/  triplets/  toolchains/  system-lib/
        |
        v
lua/ 纯微内核（17 个平台与领域无关的核心文件）
  bus（插件激活与服务注册）、abi（通用偏序门禁）、plugins（原生 .so 插件加载与 ABI 校验）、
  runner（多 Store service/task 编排）、features、graph、store、cli、exec、paths ...
        |
        v
Source/Core/ 极简 C++20 运行时 + Source/Intercept/ 编译器拦截器
  Lua 5.4 多 VM 并发池（parallel_map / parallel_dag / scan_ports）、
  原生 .so 虚表宿主（gcpkg_vtable / lua_capi）、YAML/JSON、进程与内置自举 IO
```

---

## 1. 极简 C++20 运行时（`Source/Core/`）

C++ 本体刻意保持最小体积，仅负责高吞吐原生能力与底层原语：
- 嵌入式 Lua 5.4 引擎与多 VM 并发调度池（`sys.scan_ports`、`sys.parallel_map`、`sys.parallel_dag`），使 1,630+ port 的图校验与元数据解析可在全 CPU 核并行完成；
- 高性能 `FastJson` 与 `yaml-cpp` 解析；
- 原生动态库插件宿主（`sys.load_plugin`，支持版本化虚表 `gcpkg_vtable` 与 `lua_capi` 两种 ABI 模式）；
- 进程执行、环境变量传递与文件系统原语；
- **最小自举 IO 能力（`Source/Core/BuiltinIO.cpp`）**：`libarchive` 进程内解压、`libcurl` 进程内下载与 OpenSSL `EVP_sha256` 校验，作为可插拔提供者供 `core-ports/toolchains/tar--gnu`、`curl--curl` 在 Store 尚未安装对应工具 port 时完成零宿主机工具自举。

---

## 2. 17 文件纯微内核（`lua/`）

`lua/` 严格遵守微内核纯度红线：**零硬编码工具链、构建系统、安装渠道、平台路径格式、代理格式、下载/解压机制或具体 ABI 枚举**。全部 17 个文件职责清晰：

| 文件 | 职责 |
| --- | --- |
| `lua/main.lua` | 运行时启动入口，激活插件总线并分派至 `cli` |
| `lua/gcpkg/bus.lua` | 插件发现、激活、`gcpkg.*` 模块注入与服务/命令注册表 |
| `lua/gcpkg/cli.lua` | 极简通用 CLI 分派、多次 `--ports` / `-P` 解析与内置核心命令（`run`、`store`、`help`） |
| `lua/gcpkg/runner.lua` | 可执行 port 编排器（严格先安装后运行、常驻 `service` 就绪链、`task` 执行、`--keep-alive`/`--duration`、远程 URI 分发） |
| `lua/gcpkg/plugins.lua` | 编译期原生 `.so` 插件编译/加载、Lua 侧导出白名单绑定、Store 索引与全轴 ABI 校验 |
| `lua/gcpkg/abi.lua` | 纯轴驱动的通用 ABI 偏序比对引擎（`register_axis`、`probe_host`、`compare_host`、`RING` 常量） |
| `lua/gcpkg/features.lua` | `features.yaml` 水合、`dependencies` / `build_dependencies` / `runtime_dependencies` 与特性解析 |
| `lua/gcpkg/graph.lua` | 多 VM 并发端口扫描、别名映射、依赖拆分（`deps_split`）与拓扑排序 |
| `lua/gcpkg/store.lua` | 确定性 Store 目录布局、manifest 读写与索引管理 |
| `lua/gcpkg/config.lua` | Store 路径与用户级配置的通用优先级解析 |
| `lua/gcpkg/exec.lua` | 子进程执行、工具路径溯源日志与凭据自动脱敏 |
| `lua/gcpkg/paths.lua` | 路径白名单沙箱与符号链接越界防护 |
| `lua/gcpkg/fs.lua` / `util.lua` / `json.lua` / `yaml.lua` / `log.lua` | 基础文件系统、通用工具、序列化与结构化日志 |

---

## 3. `core-ports/` 7 类核心插件层

与 `ports/` 平级并共享统一命名空间，所有插件通过各自目录的 `features.yaml` + `plugin.lua` 自描述注册（零集中孤立 YAML 表）：

1. **`core-ports/platforms/`（4）**：`linux`、`macos`、`windows`、`freebsd`——提供平台路径语义、二进制格式审计（如 `elf.lua`）、激活脚本生成。
2. **`core-ports/plugins/`（6）**：
   - `c-toolchain`：`toolchain`、`triplet`、`host_facts`、`cxx_abi_rules`、`compat`（Gate 1/2）、`compdb` 及 libc/C++ stdlib ABI 轴；
   - `recipe-engine`：`port`（含编译期/运行期依赖分离、菱形图特性收敛、`native_plugin` 自动入库）、`recipe`、`atomic`、`options`、`version`、`tools`、`port_helpers`、`build_rules`、`channels`、`providers`、`backends`、`syspkg`；
   - `relocate`：4 级迁移状态机、前缀重写、ELF 二进制重定位与 `native_plugin.path` 重定位；
   - `source-acquire`：完全可插拔的下载器、解压器（含无扩展名压缩包魔数探测）与源码获取管线；
   - `proxy`：平台无关的代理作用域解析、连通性预检与私有配置下发；
   - `workspace`：`project`、`workspace`、`managed`、`inject`、`inner`、`lockfile`。
3. **`core-ports/channels/`（22）**：OS 包管理器（`apt`/`dnf`/`pacman`/`brew`/`winget`/`scoop`/`choco` 等）、外部生态（`pkgconfig`/`vcpkg`/`conan`/`github`/`git`/`url`/`local`）与远程传输提供者（`ssh`）。
4. **`core-ports/systems/`（18）**：冷启动自举根（`cc`/`make`/`autotools`/`external`）与全部高层构建系统（`cmake`/`meson`/`gn`/`cargo`/`zig`/`go`/`npm`/`python`/`cabal`/`dune`/`dub`/`fpm`/`asdf`/`auto`）。
5. **`core-ports/triplets/`（10）**：目标平台三元组插件（`native`、`x64-linux-clang`、`x64-linux-musl-clang`、`arm64-linux-clang` 等）。
6. **`core-ports/toolchains/`（376）**：编译器、链接器、构建/归档/下载工具（`llvm-project`、`gcc--gnu`、`cmake--kitware`、`ninja--ninja-build`、`tar--gnu`、`curl--curl`、`patchelf--nixos`、`pkgconf`、`rust--rust-lang`、`zig--ziglang` 等）。
7. **`core-ports/system-lib/`（195）**：操作系统与硬件接口基础库（`numactl`、`systemd`、`dbus--freedesktop`、`liburing--axboe`、`wayland--freedesktop`、`libdrm--freedesktop` 等）。

---

## 4. 原子化 Port、编译期/运行期分离与伞包

- **唯一静态真源**：每个 port 的全部静态元数据声明在 `features.yaml` 中，`build.lua` 只描述构建或运行过程。
- **真正原子化（零重复配置、零重复编译、零 `post_install rm`）**：
  - CMake 生态标杆：`ports/abseil/`（`abseil/headers` + 22 个无环原子模块 + 零重编 `abslConfig.cmake` 伞包）；
  - 非 CMake 大仓标杆：`ports/ffmpeg/`（`platform_macros.yaml` + 纯 Lua `check_deps` 求解器 + 单组件 `atomic.mk`，彻底消除 8,345 行官方 `./configure` 与根 `Makefile` 执行）。
- **依赖严格分层**：`build_dependencies` / `build_requires` 仅用于编译与链接，`runtime_dependencies` / `runtime_requires` 驱动运行期环境与跨 Store 运行期迁移。
- **零隐藏依赖伞包**：伞包 `dependencies: []`，全部原子子模块显式列在 `features.yaml` 中，通过 `recipe.meta {}` 或聚合 `*Config.cmake` 零重编复用 Store 槽位。

---

## 5. Store 布局与作用域

每个已安装的 port 变体具有碰撞免疫的确定性 key：

```text
<store>/cache/                        下载与隔离缓存
<store>/src/<key>/                    解压后的上游源码（路径稳定，供 clangd 跳转）
<store>/build/<key>/                  out-of-tree 构建目录
<store>/pkg/<key>/                    安装 prefix（含 lib/、include/、bin/、lib/pkgconfig/、lib/cmake/）
<store>/manifest/<key>.json           产物清单（含 scope、compat_ring、build_deps、runtime_deps、native_plugin、relocation）
<store>/.gcpkg/installed-plugins.json Store 原生 .so 插件 O(1) 注册索引
<store>/compdb/                       每个 port 的编译数据库
<store>/logs/<key>.log                完整构建日志（含 [gcpkg:tool] 与 [gcpkg:exec] 溯源）
```

---

## 6. 编译拦截、依赖注入与可执行运行

- **编译拦截与合并**：`gcpkg-intercept` 挂接在 `CC` / `CXX` 包装层，将编译调用写入 JSONL；与 CMake/Meson/GN/Ninja 原生 compdb 及依赖 manifest compdb 合并归一化后输出项目根 `compile_commands.json`。
- **多构建系统依赖注入**：`gcpkg inject` 与 `workspace build` 在 `.gcpkg/inject/` 下生成同一份依赖视图的多种原生格式（CMake、Meson、GN、Makefile、Shell env、pkg-config、JSON 与 Conan）。详见 [DEPENDENCY_INJECTION.md](DEPENDENCY_INJECTION.md)。
- **插件运行与多 Store 编排**：`gcpkg run` 严格按运行期依赖加载预编译 `.so` 插件与多 Store `service`/`task` 节点，详见 [PLUGINS_AND_RUNTIME.md](PLUGINS_AND_RUNTIME.md)。
