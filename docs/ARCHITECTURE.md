# 架构与工作原理

`gcpkg` 采用**极简 C++ 自举运行时 + Lua 引擎**的双层内核设计，向上分为项目/工作区、解析与 Store、构建与注入、统一编译数据库四层：

```text
项目 / 工作区
  gcpkg.yaml、gcpkg.lua、gcpkg.lock、workspace.yaml、workspace.lock
        |
        v
解析与 Store 层
  port 搜索、features/options、多版本与变体 key、拓扑依赖图、
  tools（store 优先）-> 内置自举运行时（libcurl/libarchive/SHA-256）、
  scope（store vs system）与 relocate（前缀重写 + patchelf）
        |
        v
构建与注入层
  CMake / Meson / GN / Autotools / Makefile / CC / Python / Cargo / Go / Zig / npm / Conan
  gcpkg-intercept、toolchain、env、pkg-config、JSON 清单、跨平台 syspkg 后端
        |
        v
统一编译数据库
  compile_commands.json + .clangd
```

## 极简 C++ 运行时（`Source/Core/`）

C++ 本体刻意保持最小体积，仅负责：
- 嵌入式 Lua 5.4 沙箱与 `yaml-cpp` 解析；
- 进程执行、环境变量传递与文件系统原语；
- **最小自举三件套（`Source/Core/BuiltinIO.cpp`）**：`libarchive` 进程内解压（`.tar.*`/`.zip`）、`libcurl` 进程内下载、OpenSSL `EVP_sha256` 校验，用于 Store 尚未安装对应工具 port 时的首次零宿主机工具自举。

## 微内核与 `core-ports/` 插件层（`core-ports/{channels,systems,triplets,suites}/`）

- **纯净微内核（`lua/gcpkg/` + `Source/Core/`）**：核心引擎不包含任何写死的构建系统、安装渠道或目标平台实现；`lua/gcpkg/build/{cc,make,autotools,external}.lua` 仅为向 `core-ports/systems/*` 转发的薄代理。
- **独立平级 `core-ports/` 端口根（与 `ports/` 统一命名空间、互相引用）**：
  - `core-ports/systems/`（+ `build-systems.yaml`）：全部 17 套版本化构建系统插件，包括冷启动自举根（`systems/cc`、`systems/make`、`systems/autotools`、`systems/external`，默认走 `system` 模式）与高层构建系统（`systems/cmake`、`systems/meson`、`systems/gn`、`systems/cargo`、`systems/zig`、`systems/go`、`systems/npm`、`systems/python`、`systems/cabal`、`systems/dune`、`systems/dub`、`systems/fpm`、`systems/asdf`）。
  - `core-ports/channels/`（+ `install-channels.yaml`）：全部 19 套 OS 与外生态安装渠道插件（`apt`、`dnf`、`winget`、`brew`、`system`、`pkgconfig`、`vcpkg`、`conan`、`github` 等）。
  - `core-ports/triplets/`（+ `probes.yaml`）：全部目标平台/ABI Triplet 插件（`native`、`x64-linux-clang`、`x64-linux-musl-clang`、`arm64-linux-clang` 等）。
  - `core-ports/suites/`：组合元包（`suites/cmake`、`suites/meson`、`suites/gn`、`suites/autotools` 等），自由引用 `ports/` 与 `core-ports/` 内的工具与规则端口。
- **面向未来的零内核改动扩展**：新增任意构建系统、安装渠道或目标 Triplet 只需在 `core-ports/` 或项目 `gcpkg-ports/` 下添加对应端口，无需修改一行 `lua/gcpkg/` 核心代码。

## Port、原子化与伞包

- `ports/<name>/build.lua` 描述构建逻辑：优先使用 `gcpkg.recipe` 声明式 recipe 或独立精简的原子 `CMakeLists.txt` / `gcpkg.build.cc`，通过 `require("gcpkg.atomic")` 复用版本号/SOVERSION 自动探测、版本范围分派（`version_dispatch`）、动态源码发现与依赖参数聚合。
- **端口目录组织（库名优先 `<pkg>--<owner>` + 任意深度树 + 内层辅助规则端口）**：
  - **三层正交分隔符**：词内连接使用单 `-`（`whisper-cpp`、`redpanda-data`）；库名与仓库持有者使用双 `--`（`sokol--floooh`、`redpanda--redpanda-data`、`zlib--madler`，官方同名生态如 `chromium`、`llvm-project`、`ffmpeg` 省略冗余后缀）；树形嵌套层级使用 `/`（`sokol--floooh/gfx`、`chromium/base/numerics`、`chromium/blink/css`、`llvm-project/clang/sema`）。目录路径即为规范 Port ID，按库名首字母自然浏览，同名 fork（如 `zlib--madler` / `zlib--cloudflare`）物理上相邻零冲突。
  - **任意深度嵌套树与多层次内层辅助端口**：任意包含 `build.lua` 的目录即是一个 port（中间节点也可同时作为子树伞包并拥有子节点）。各层级的共享 Lua 构建辅助规则本身作为**一等版本化辅助端口**就近放置于对应子树内层（如生态级 `ports/chromium/build-rules/`、`core-ports/llvm-project/build-rules/`，以及子系统级 `ports/chromium/blink/idl-rules/`），安装后导出 `<prefix>/share/gcpkg-rules/<rule>.lua`；子包通过标准 `dependencies` + `ctx.load_rule("<rules-port>", "<rule>")` 加载，自动参与依赖图、锁定与缓存哈希。
  - **显式别名表（`ports/aliases.yaml`）**：仅对显式声明的经典短名（如 `zlib: zlib--madler`、`sokol: sokol--floooh`）做确定性映射，**绝不隐式猜测叶子名**；`ports/` 内部依赖、示例、`gcpkg.lock` 与 `manifest` 一律记录规范全路径 ID，Store 扁平键将 `/` 映射为 `__`（如 `sokol--floooh__gfx-1.0.0`）。
  - **`lua/gcpkg/` 引擎本体严格保持 100% 与具体 port 无关**，不存放任何特定库或生态的定制逻辑，也不存在扁平公共脚本杂物目录。
- `ports/<name>/features.yaml` 是全部静态元数据的唯一真源（`port`、`version`、`version_range`、`license`、`homepage`、`description`、`abi_surface`、`stdlib_support`、`compat_ring`、`source`、`dependencies`、`channels`、`options`、`features`、`versions`）；`build.lua` 只描述构建过程。
- 伞包通过 `recipe.meta {}` 零重编译聚合原子子包（`dependencies: []`，全部子模块显式列于 `features.yaml`），透传全部头文件、库目录、链接库、宏与二进制目录。

## Store 布局与作用域

每个已安装的 port 变体具有确定性 key（默认变体如 `zlib-1.3.1`，非默认特性/选项组合追加变体哈希后缀以便多版本、源码/二进制共存）：

```text
<store>/cache/             下载与 pip/xdg 隔离缓存
<store>/src/<key>/         解压后的上游源码（路径稳定，供 clangd 跳转）
<store>/build/<key>/       out-of-tree 构建目录
<store>/pkg/<key>/         安装 prefix
<store>/manifest/<key>.json  产物清单（含 scope、system_effects、relocation）
<store>/compdb/            每个 port 的编译数据库
<store>/logs/<key>.log     完整构建日志（含 [gcpkg:tool] 与 [gcpkg:exec] 工具路径及命令）
```

每个 manifest 均显式记录 `scope`（`"store"` 或 `"system"`）及 `relocation`（`copy` / `rewrite-prefix` / `patchelf` / `reinstall`），供 `gcpkg migrate-info` 与 `gcpkg relocate` 执行安全迁移。

## 工具解析与跨平台后端

1. 核心工具优先使用 `$GCPKG_STORE/pkg/<tool>-*/bin/<tool>`（`lua/gcpkg/tools.lua`），未安装时回退到 `gcpkg` 内置极简 C++ 自举运行时，最后才回退宿主机 `PATH`。
2. 跨平台 OS 包管理器（Linux `apt`/`dnf`/`pacman`/`apk`/`zypper`/`nix`、macOS `brew`/`macports`、Windows `winget`/`scoop`/`choco`、FreeBSD `pkg`）由 `lua/gcpkg/syspkg.lua` 与 `lua/gcpkg/backends.lua` 统一适配，并强制标记为 `scope = "system"`。

## 编译拦截与合并

`gcpkg-intercept` 挂接在 `CC` / `CXX` 包装层，将每次编译调用写入 JSONL；与 CMake/Meson/GN/Ninja 原生 compdb 及依赖 manifest compdb 合并归一化后输出项目根 `compile_commands.json`。

## 依赖注入

`gcpkg inject` 与 `workspace build` 在 `.gcpkg/inject/` 下生成同一份依赖视图的多种原生格式（CMake toolchain/cache、Meson native、GN `.gni`、Makefile flags、shell env、pkg-config、`gcpkg-deps.json` 与 Conan 清单），无需改写上游项目构建脚本。详见 [DEPENDENCY_INJECTION.md](DEPENDENCY_INJECTION.md)。

## 引擎模块索引

| 文件 | 职责 |
| --- | --- |
| `Source/Core/BuiltinIO.cpp` | 最小内置自举原语（`libarchive`、`libcurl`、`EVP_sha256`） |
| `lua/gcpkg/cli.lua` | CLI 命令分派、参数解析、`doctor`、`migrate-info`、`relocate` |
| `lua/gcpkg/config.lua` | Store、默认 provider 与用户级配置优先级 |
| `lua/gcpkg/port.lua` | 单个 port 的准备、构建、变体共存与 manifest 生成 |
| `lua/gcpkg/atomic.lua` | 原子 port 通用库（版本探测/分派、动态源码收集、依赖聚合、`.pc` 生成） |
| `lua/gcpkg/relocate.lua` | `store`/`system` 作用域分类、文本前缀重写与 `patchelf` RPATH 重定位 |
| `lua/gcpkg/tools.lua` | Store 优先的核心工具解析与 `PATH` 注入 |
| `lua/gcpkg/syspkg.lua` | 跨平台 OS 包管理器统一封装（`apt`/`brew`/`winget` 等） |
| `lua/gcpkg/backends.lua` | 元包管理器后端注册（`native`/`pkgconfig`/`vcpkg`/`github`/`git`/`url`/`local`/`syspkg` 等） |
| `lua/gcpkg/features.lua` | YAML 特性、版本表、条件依赖与互斥检查 |
| `lua/gcpkg/options.lua` | 声明式 `options` 解析、类型校验与命令行/项目覆盖 |
| `lua/gcpkg/graph.lua` | 依赖图验证与自底向上拓扑排序 |
| `lua/gcpkg/project.lua` | 项目构建、依赖安装、锁文件与 compdb 合并 |
| `lua/gcpkg/workspace.lua` | 项目脚手架与用户级依赖清单 |
| `lua/gcpkg/managed.lua` | 多仓库工作区同步与拓扑构建 |
| `lua/gcpkg/inject.lua` | 跨构建系统依赖注入文件生成 |
| `lua/gcpkg/recipe.lua` | 声明式 recipe（`cmake`/`meson`/`autotools`/`make`/`gn`/`header`/`python`/`cargo`/`go`/`zig`/`npm`/`meta`） |
| `lua/gcpkg/build_rules.lua` | 微内核构建系统插件加载器（解析 `build-systems.yaml`，按需从工具 port 加载规则） |
| `lua/gcpkg/build/*.lua` | 薄分发代理（转发至 `core-ports/systems/{cc,make,autotools,external}/` 与自动分发 `auto`） |
| `lua/gcpkg/exec.lua` | 子进程执行、工具路径日志记录与凭据脱敏 |
| `lua/gcpkg/proxy.lua` | 代理作用域解析、可达性探查与凭据脱敏 |
| `lua/gcpkg/net.lua` | 下载、解压、Git clone、SHA-256 与缓存标记 |
