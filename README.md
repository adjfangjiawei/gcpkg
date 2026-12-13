# gcpkg

`gcpkg` 是一个面向 C/C++ 与多语言生态的**纯微内核原子化元包管理器与通用插件运行时**：上层统一管理项目、工作区、多版本依赖、编译期/运行期依赖分离、跨 Store 迁移、IDE 编译数据库以及可执行服务/任务插件编排（`gcpkg run`）；下层通过完全可插拔的 `core-ports/` 将 CMake、Meson、GN、Autotools、Makefile、Python、Cargo、Go、Zig、npm、Conan 及各平台 OS 包管理器接入同一个确定性 Store。

## 核心特性

- **纯微内核 + 7 类 `core-ports/` 插件层**：`lua/` 仅保留 **17 个**零领域硬编码的微内核模块（零硬编码工具链、构建系统、安装渠道、平台路径、代理格式、下载/解压器或具体 ABI 列表）；全部平台适配（`platforms/`）、核心引擎插件（`plugins/`）、安装渠道（`channels/`）、构建系统（`systems/`）、目标平台三元组（`triplets/`）、基础工具链（`toolchains/`）与系统级库（`system-lib/`）均作为自描述端口统一维护在 `core-ports/` 下，支持零内核改动自由替换与扩展。
- **通用插件宿主与可执行 Port 运行时（`gcpkg run`）**：支持编译期原生动态库插件（`.so`/`.dylib`/`.dll`，`gcpkg_vtable` / `lua_capi` 双 ABI 模式 + Lua 侧显式导出白名单 + Store 插件索引 + 加载前全轴 ABI 校验），以及长期运行 `service` / 前台 `task` 可执行端口；严格实行**先安装后运行**（`E_NOT_INSTALLED`）与**编译期/运行期依赖分离**（`build_dependencies` vs `runtime_dependencies`），支持跨多个本地或 `ssh://` 远程 Store 一键编排运行（`--keep-alive`、`--duration=SEC`）。
- **库名优先的任意深度树形注册表（1,630+ ports）**：采用 `<pkg>--<owner>[/<subport>...]` 规范命名（如 `abseil/strings`、`ffmpeg/avcodec`、`sokol--floooh/gfx`、`zlib--madler`），大型仓库按最小可复用目标单元拆分为真正零重复编译、零冗余配置的原子子包（以 `ports/abseil/` 与零 `./configure` 的 `ports/ffmpeg/` 为标杆），由零重编译伞包聚合，并通过显式 `ports/aliases.yaml` 兼容经典短名。
- **多版本与源码/二进制共存**：同一库的多个版本、源码编译模式与二进制模式（如 `llvm-project`、`rust`、`tar`、`cmake` 等）以独立变体 key 在同一 Store 中共存，支持默认 provider 设定与显式版本依赖。
- **声明式选项与零硬编码**：全部静态元数据（版本、源码、依赖、选项、特性、渠道）以 `features.yaml` 为唯一真源，`build.lua` 只描述构建或运行过程；项目 `gcpkg.yaml` 或命令行 `-o` 可随时覆盖，不同选项组合自动隔离缓存。
- **多 `--ports` 目录与严格作用域/迁移治理**：支持多次指定 `--ports DIR1 --ports DIR2`（或 `--ports DIR1:DIR2`、`--add-ports` / `-P`）挂载外部或项目私有端口仓库；每个已安装包在 manifest 中明确记录 `scope`（`store` 或 `system`）、四环耦合级别（Ring 0..3）与 4 级迁移决策（`reuse-direct` / `rewrite-prefix` / `patchelf` / `rebuild`），支持 `gcpkg migrate-info`、`gcpkg relocate` 与 `gcpkg migrate`。
- **C++ 多 VM 并发与统一编译数据库**：C++ 核心支持多线程扫描与多 Lua VM 并行调度（`parallel_map` / `parallel_dag`）；自动合并拦截层、CMake/Meson/GN/Ninja 原生 compdb 与依赖 manifest compdb，生成项目根 `compile_commands.json`，配合 clangd 实现跨依赖源码精准跳转。

---

## 最小系统依赖与编译安装

### 运行预编译二进制
- 操作系统基础 C/C++ 运行库与 POSIX Shell（`/bin/sh` + 基本文件命令）。
- 构建应用级 C/C++ 库时，仅需宿主机 C 运行库/系统头文件与 C/C++ 编译器（推荐 Clang，也可通过 `llvm` port 获取）；**无需宿主机预装 `tar`、`unzip`、`curl`、`sha256sum`、`cmake`、`ninja`、`meson`、`pkgconf` 等工具**，全部可由 `gcpkg` 通过可插拔工具/自举提供者在 Store 内管理。完整边界见 [docs/BOOTSTRAP_AND_MIGRATION.md](docs/BOOTSTRAP_AND_MIGRATION.md)。

### 从源码编译 `gcpkg`

所需依赖：C++20 编译器、CMake >= 3.28、Ninja/Make、`pkg-config`、`lua5.4`、`yaml-cpp`，以及内置自举提供者所需的 `libarchive`、`libcurl`、`libcrypto`（OpenSSL）。

```bash
# Debian / Ubuntu 可直接运行辅助脚本准备编译依赖
bash ./setup-gcpkg-toolchain.sh

cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build -j
./build/bin/gcpkg doctor
```

---

## 配置全局 Store

Store 保存下载缓存、源码树、构建目录、安装 prefix、manifest、原生插件索引、编译数据库与构建日志。建议显式配置一个专用目录：

```bash
./build/bin/gcpkg store set /path/to/gcpkgstore
./build/bin/gcpkg store show
./build/bin/gcpkg doctor
```

Store 路径优先级（由高到低）：`--store` > `GCPKG_STORE` > `GCPKG_HOME` > 用户级 `config.yaml` > 默认 `~/.gcpkg`。详见 [docs/CONFIGURATION.md](docs/CONFIGURATION.md)。

---

## 常用命令参考

```bash
# 注册表查询、校验与多 port 安装（支持多次 --ports 或 -P 叠加外部仓库）
gcpkg ports --ports ./ports
gcpkg search compression --ports ./ports
gcpkg info ffmpeg/avcodec --ports ./ports
gcpkg versions fmt --ports ./ports
gcpkg graph ffmpeg/avformat --ports ./ports
gcpkg check --ports ./my-ports --ports ./ports
gcpkg install ffmpeg/avutil ffmpeg/avcodec[x264] --ports ./ports -j 8
gcpkg install zlib@1.2.13 --ports ./ports
gcpkg install fmt@10.2.1 -o fmt:shared=true --ports ./ports
gcpkg features ffmpeg/avcodec --ports ./ports

# 可执行插件运行与多 Store 服务编排（先安装后运行；支持 --keep-alive / --duration=SEC）
gcpkg install --store ./s_srv --ports ./my-ports --ports ./ports my-service
gcpkg install --store ./s_cli --ports ./my-ports --ports ./ports my-client
gcpkg run --ports ./my-ports --ports ./ports \
  --store ./s_srv my-service \
  --store ./s_cli my-client
gcpkg run --duration=10 --ports ./my-ports --store ./s_srv my-service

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

# 代理、后端、构建系统与外部 SDK
gcpkg proxy http://proxy.example:3128 -g
gcpkg proxy --check
gcpkg proxy --unset -g
gcpkg install curl --no-proxy
gcpkg systems
gcpkg channels
gcpkg externals

# 工具链、Triplet 与交叉编译
gcpkg toolchain
gcpkg triplet list
gcpkg build apps/demo --target=aarch64-linux-gnu --sysroot=/srv/sysroot
```

`--ports` 支持重复传参（`--ports DIR1 --ports DIR2`）、冒号分隔（`--ports DIR1:DIR2`）及追加参数 `--add-ports` / `-P`；项目私有 port 置于 `<project>/gcpkg-ports/`，用户级 port 置于 `$GCPKG_HOME/ports/`。

---

## 文档导航

| 文档 | 内容 |
| --- | --- |
| [docs/REQUIREMENTS_AND_PRINCIPLES.md](docs/REQUIREMENTS_AND_PRINCIPLES.md) | **核心工程宪法（永久存根）**：纯微内核边界、原子化构建入口铁律、版本韧性、Clang-first、ABI/迁移与远程范式要求 |
| [docs/PLUGINS_AND_RUNTIME.md](docs/PLUGINS_AND_RUNTIME.md) | **插件运行时与 `gcpkg run`**：编译期原生 `.so` 插件、可执行 `service`/`task` 编排、编译期/运行期依赖分离与跨机 Store 分发 |
| [docs/ABI_AND_MIGRATION.md](docs/ABI_AND_MIGRATION.md) | 动态 ABI 轴、双端环境画像、四环耦合模型、4 级迁移状态机、`libc++`/`libstdc++`/Zig/musl 与冲突门禁 |
| [docs/BOOTSTRAP_AND_MIGRATION.md](docs/BOOTSTRAP_AND_MIGRATION.md) | 最小宿主机自举依赖、可插拔工具解析优先级、日志溯源、`store`/`system` 作用域与跨机重定位 |
| [docs/REMOTE_AND_EMBEDDED.md](docs/REMOTE_AND_EMBEDDED.md) | 远程多范式通信（`ssh-stdio`/`ssh-exec`/`tcp-rpc`）、构建位置策略、远端运行时部署与嵌入式治理设计 |
| [docs/CONFIGURATION.md](docs/CONFIGURATION.md) | Store、多 `--ports` 搜索路径、代理、环境变量与配置优先级 |
| [docs/TOOLCHAIN.md](docs/TOOLCHAIN.md) | Clang + LLD 默认策略、`toolchains/llvm-project`、Triplet 插件、交叉编译与编译器标志优先级 |
| [docs/PORTS.md](docs/PORTS.md) | Port 目录规范、原子化标杆（Abseil / FFmpeg）、特性、版本覆盖与外部 SDK 说明 |
| [docs/EXTENDING.md](docs/EXTENDING.md) | 编写原子 `build.lua` / `features.yaml`、编译期/运行期依赖、原生插件与可执行 port |
| [docs/PROJECTS.md](docs/PROJECTS.md) | 项目创建、依赖声明、变体覆盖、作用域与锁文件 |
| [docs/MANAGED_WORKSPACES.md](docs/MANAGED_WORKSPACES.md) | 多仓库工作区、Git 同步与拓扑构建 |
| [docs/DEPENDENCY_INJECTION.md](docs/DEPENDENCY_INJECTION.md) | CMake toolchain/cache、Meson native、GN、Makefile、env 与 JSON 注入 |
| [docs/CONAN.md](docs/CONAN.md) | 将 Conan 作为项目内层包管理器接入 |
| [docs/BUILD_SYSTEMS.md](docs/BUILD_SYSTEMS.md) | 可插拔构建系统插件（`core-ports/systems/`）与编译数据库采集机制 |
| [docs/PROXY.md](docs/PROXY.md) | 代理配置、凭据自动脱敏与绕过规则 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | C++ 多 VM 运行时、17 文件纯 Lua 微内核、`core-ports/` 插件层与 Store 布局 |
| [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) | `doctor` 诊断、构建日志排查与常见问题 |

---

## 仓库结构

```text
Source/Core/              极简 C++20 运行时（Lua 5.4 多 VM 并发、YAML/JSON、原生 .so 插件加载、进程/自举 IO）
Source/Intercept/         编译器调用拦截器（采集 compile_commands）
lua/                      17 文件纯微内核（bus、abi、plugins、runner、features、graph、store、cli 等，零领域硬编码）
core-ports/               7 类微内核核心插件端口根（platforms、plugins、channels、systems、triplets、toolchains、system-lib）
ports/<name>/             应用与第三方库原子/伞包 port 定义（features.yaml + build.lua + examples/）
examples/                 可直接构建的完整示例项目
tests/                    回归自检脚本与离线测试套件
docs/                     用户文档
```

---

## 开源协议

本项目采用 OSI 认证的最宽松开源协议 **[BSD Zero Clause License (0BSD)](LICENSE)**——允许任何个人与组织免费、无限制地使用、复制、修改、合并、发布、分发与商用，无署名或传染性限制。
