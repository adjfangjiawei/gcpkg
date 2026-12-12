# gcpkg

`gcpkg` 是一个面向 C/C++ 与多语言生态的**原子化元包管理器**：上层统一管理项目、工作区、多版本依赖、Store 迁移与 IDE 编译数据库，下层将 CMake、Meson、GN、Autotools、Makefile、Python、Cargo、Go、Zig、npm、Conan 以及各平台 OS 包管理器接入同一个确定性 Store。

## 核心特性

- **库名优先的任意深度树形注册表（1,300+ ports）**：采用 `<pkg>--<owner>[/<subport>...]` 规范命名（如 `sokol--floooh/gfx`、`zlib--madler`、`chromium/base/numerics`、`llvm/build-rules`），按库名首字母自然浏览、防重名并支持同名 fork 并存；大型仓库按子库、CLI 与内层辅助构建规则拆分为可独立复用的原子 port，由零重编译伞包（`recipe.meta`）聚合，并通过显式 `ports/aliases.yaml` 兼容经典短名。
- **多版本与源码/二进制共存**：同一库的多个版本、源码编译模式与二进制模式（如 `llvm`、`rust`、`tar`、`cmake` 等）以独立变体 key 在同一 Store 中共存，支持默认 provider 设定与显式版本依赖。
- **声明式选项与零硬编码**：所有上游编译开关通过 `features.yaml` 声明，项目 `gcpkg.yaml` 或命令行 `-o` 可随时覆盖，不同选项组合自动隔离缓存。
- **纯净微内核与可插拔构建系统**：`gcpkg` C++ 二进制本体仅内置最小自举三件套（`libarchive`、`libcurl`、`EVP_sha256`）；`lua/gcpkg/build/` 仅保留 5 个最小自举原语（`cc`/`make`/`autotools`/`external`/`auto`，共 ~15 KiB）；CMake、Meson、GN、Python、Cargo、Go、Zig、npm 及未来扩展的任意构建系统均作为版本化规则端口维护在 `ports/<tool>/build-rules/` 并由 `ports/build-systems.yaml` 声明加载；所有工具优先使用 Store 内 `gcpkg` 管理的工具 port。
- **明确的作用域与跨机迁移**：每个已安装包在 manifest 中明确记录 `scope`（`store` 或 `system`）与重定位策略（`copy` / `rewrite-prefix` / `patchelf` / `reinstall`），提供 `gcpkg migrate-info` 与 `gcpkg relocate` 一键迁移。
- **跨平台生态接入**：支持 Linux（`apt`/`dnf`/`pacman`/`apk`/`zypper`/`nix`）、macOS（`brew`/`macports`）、Windows（`winget`/`scoop`/`choco`）、FreeBSD（`pkg`），以及零样板 `github:`/`git:`/`url:`/`local:`/`pkgconfig:`/`vcpkg:` 后端。
- **统一编译数据库**：自动合并拦截层、CMake/Meson/GN/Ninja 原生 compdb 与依赖 manifest compdb，生成项目根 `compile_commands.json`，配合 clangd 实现跨依赖源码精准跳转。

---

## 最小系统依赖与编译安装

### 运行预编译二进制
- 操作系统基础 C/C++ 运行库与 POSIX Shell（`/bin/sh` + 基本文件命令）。
- 构建应用级 C/C++ 库时，仅需宿主机 C 运行库/系统头文件与 C/C++ 编译器（推荐 Clang，也可通过 `llvm` port 获取）；**无需宿主机预装 `tar`、`unzip`、`curl`、`sha256sum`、`cmake`、`ninja`、`meson`、`pkgconf` 等工具**，全部可由 `gcpkg` 自举并在 Store 内管理。完整边界见 [docs/BOOTSTRAP_AND_MIGRATION.md](docs/BOOTSTRAP_AND_MIGRATION.md)。

### 从源码编译 `gcpkg`

所需依赖：C++20 编译器、CMake >= 3.28、Ninja/Make、`pkg-config`、`lua5.4`、`yaml-cpp`，以及内置自举三件套 `libarchive`、`libcurl`、`libcrypto`（OpenSSL）。

```bash
# Debian / Ubuntu 可直接运行辅助脚本准备编译依赖
bash ./setup-gcpkg-toolchain.sh

cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build -j
./build/bin/gcpkg doctor
```

---

## 配置全局 Store

Store 保存下载缓存、源码树、构建目录、安装 prefix、manifest、编译数据库与构建日志。建议显式配置一个专用目录：

```bash
./build/bin/gcpkg store set /path/to/gcpkgstore
./build/bin/gcpkg store show
./build/bin/gcpkg doctor
```

Store 路径优先级（由高到低）：`--store` > `GCPKG_STORE` > `GCPKG_HOME` > 用户级 `config.yaml` > 默认 `~/.gcpkg`。详见 [docs/CONFIGURATION.md](docs/CONFIGURATION.md)。

---

## 常用命令参考

```bash
# 注册表查询、校验与安装
gcpkg ports --ports ./ports
gcpkg search compression --ports ./ports
gcpkg info libqhull --ports ./ports
gcpkg versions fmt --ports ./ports
gcpkg graph poco-json --ports ./ports
gcpkg check --ports ./ports
gcpkg install poco-json --ports ./ports -j 8
gcpkg install zlib@1.2.13 --ports ./ports
gcpkg install fmt@10.2.1 -o fmt:shared=true --ports ./ports
gcpkg features openssl --ports ./ports

# 项目工作流
gcpkg new apps/demo --name=demo
gcpkg add zlib@1.2.13 fmt@10.2.1 -C apps/demo
gcpkg add github:ocornut/imgui@v1.91.5 -C apps/demo
gcpkg set opencv:shared=true -C apps/demo
gcpkg add --local mylib -C apps/demo
gcpkg install -C apps/demo
gcpkg build apps/demo --ports ./ports
gcpkg compdb apps/demo
gcpkg list -C apps/demo

# 多仓库工作区与依赖注入
gcpkg workspace new ws --name=my-workspace
gcpkg workspace add -C ws --name=app --url=https://example.com/app.git --system=conan,cmake
gcpkg workspace sync -C ws
gcpkg workspace build -C ws --ports ./ports
gcpkg inject apps/demo --install --system=cmake

# Store 作用域审计、跨机 SSH 迁移与直接远程安装
gcpkg migrate-info
gcpkg migrate-info tar
gcpkg relocate /old/store /new/store --dry-run
gcpkg relocate /old/store /new/store
gcpkg migrate /local/store ssh://user@host:22/opt/store --pkg=qhull-cli --with-gcpkg
gcpkg install quickjs-cli --store ssh://user@host:22/opt/store --ports ./ports

# 代理、后端与外部 SDK
gcpkg proxy http://proxy.example:3128 -g
gcpkg proxy --check
gcpkg proxy --unset -g
gcpkg install curl --no-proxy
gcpkg backends
gcpkg externals

# 工具链、LLVM 与交叉编译
gcpkg toolchain
gcpkg llvm show
gcpkg llvm use /usr/lib/llvm-23
gcpkg build apps/demo --target=aarch64-linux-gnu --sysroot=/srv/sysroot
```

`--ports` 支持 `DIR[:DIR...]` 多根目录；项目私有 port 置于 `<project>/gcpkg-ports/`，用户级 port 置于 `$GCPKG_HOME/ports/`。

---

## 文档导航

| 文档 | 内容 |
| --- | --- |
| [docs/REQUIREMENTS_AND_PRINCIPLES.md](docs/REQUIREMENTS_AND_PRINCIPLES.md) | **核心工程宪法（永久存根）**：微内核边界、原子化构建入口铁律、版本韧性、Clang-first、ABI/迁移与远程范式要求 |
| [docs/ABI_AND_MIGRATION.md](docs/ABI_AND_MIGRATION.md) | 双端环境画像、四环耦合模型、4 级迁移状态机、`libc++`/`libstdc++`/Zig/musl、多版本共存与冲突门禁 |
| [docs/BOOTSTRAP_AND_MIGRATION.md](docs/BOOTSTRAP_AND_MIGRATION.md) | 最小宿主机自举依赖、工具解析优先级、日志溯源、`store`/`system` 作用域、跨机重定位与跨平台系统包后端 |
| [docs/REMOTE_AND_EMBEDDED.md](docs/REMOTE_AND_EMBEDDED.md) | 远程多范式通信（`ssh-stdio`/`ssh-exec`/`tcp-rpc`）、构建位置策略、远端运行时部署与嵌入式烧录/监控/调试治理设计 |
| [docs/CONFIGURATION.md](docs/CONFIGURATION.md) | Store、port 搜索路径、代理、环境变量与配置优先级 |
| [docs/TOOLCHAIN.md](docs/TOOLCHAIN.md) | Clang 默认策略、LLVM 统一 port、交叉编译与编译器标志优先级 |
| [docs/PORTS.md](docs/PORTS.md) | Port 目录、特性、版本覆盖与外部 SDK 说明 |
| [docs/EXTENDING.md](docs/EXTENDING.md) | 编写原子 `build.lua` / `features.yaml`、`gcpkg.atomic` 公共能力与声明式 recipe |
| [docs/PROJECTS.md](docs/PROJECTS.md) | 项目创建、依赖声明、变体覆盖、作用域与锁文件 |
| [docs/MANAGED_WORKSPACES.md](docs/MANAGED_WORKSPACES.md) | 多仓库工作区、Git 同步与拓扑构建 |
| [docs/DEPENDENCY_INJECTION.md](docs/DEPENDENCY_INJECTION.md) | CMake toolchain/cache、Meson native、GN、Makefile、env 与 JSON 注入 |
| [docs/CONAN.md](docs/CONAN.md) | 将 Conan 作为项目内层包管理器接入 |
| [docs/BUILD_SYSTEMS.md](docs/BUILD_SYSTEMS.md) | 支持的构建系统与编译数据库采集机制 |
| [docs/PROXY.md](docs/PROXY.md) | 代理配置、凭据自动脱敏与绕过规则 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | C++ 最小自举运行时、Lua 引擎模块、Store 布局与 compdb 合并原理 |
| [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) | `doctor` 诊断、构建日志排查与常见问题 |

---

## 仓库结构

```text
Source/Core/              极简 C++ 运行时（Lua 5.4、YAML、进程执行、内置自举解压/下载/SHA-256）
Source/Intercept/         编译器调用拦截器（采集 compile_commands）
lua/gcpkg/                Lua 引擎、atomic 公共库、relocate、tools、syspkg、recipe、build adapters、CLI
ports/<name>/             原子与伞包 port 定义（build.lua + features.yaml + examples/）
examples/                 可直接构建的完整示例项目
tests/                    回归自检脚本与离线测试套件
docs/                     用户文档
```

---

## 开源协议

本项目采用 OSI 认证的最宽松开源协议 **[BSD Zero Clause License (0BSD)](LICENSE)**——允许任何个人与组织免费、无限制地使用、复制、修改、合并、发布、分发与商用，无署名或传染性限制。
