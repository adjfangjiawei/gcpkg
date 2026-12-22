# gcpkg

`gcpkg` 是一个面向 C/C++、多语言工具链与通用可执行服务编排的**微内核原子化元包管理器与插件运行时**。

它的核心设计非常简单直接：
- **极简微内核**：C++20 核心（`Source/Core/`，13 个源码/头文件）仅链接 `Lua 5.4` 与 `yaml-cpp`（无 `libcurl`/`libarchive`/`OpenSSL` 依赖），提供进程与字节流管道、全时单文件完整路径可执行白名单（`E_UNREGISTERED_EXECUTABLE`）、内核级形式化隔离（Linux Seccomp-BPF / Windows JobObject）、文件系统与 OS 锁、原生模块加载（`PluginABI` v1.2）、YAML/JSON/SHA-256 与多 VM 并发调度；Lua 微内核（`lua/`，25 个文件）负责三层身份依赖图规划、多输出安装/卸载事务、动态多轴 ABI 代数、依赖作用域隔离、操作安全守卫（`--safe`）、通用零副作用形式化验证（`--formal-test`）与可执行端口编排。
- **三个正交端口根目录与可插拔远程注册表**：
  - `plugins/`（110 个插件）：全部可扩展能力插件（二进制格式解析、OS/架构/运行时/硬件画像、下载/解压/VCS、工具链驱动与编译拦截器、构建系统、OS 包管理器渠道、远程 Store 协议、HTTP 远程 Port 注册表与应用商城服务端、重定位与迁移、策略校验 `policy/atomic`、工作区项目管理、沙箱、IO/IPC 等）。
  - `sys-ports/`（10 个系统 CLI 边界封装，随生态按需扩展）：OS、内核与硬件驱动边界系统库及各平台包管理器 CLI 薄封装（`apt-cli`/`dnf-cli`/`pacman-cli`/`apk-cli`/`zypper-cli`/`pkg-cli`/`brew-cli`/`winget-cli`/`scoop-cli`/`choco-cli` 等）。
  - `ports/`（1824 个活跃功能点原子端口，覆盖 23 个核心家族，其中 19 个已按 `ports/curl` 尺度完成代码行级原子化并真机实编验收，见 [docs/PORTS.md](docs/PORTS.md) §4）：编译器与 SDK（`llvm-project` 23.1.7 含官方 `apt-llvm`、`gcc--gnu` 16.2.0、`msvc--microsoft` 19.44.35230、`winsdk--microsoft` 10.0.28000.3231（粗粒度待按需重建）、`zig--ziglang` 0.17.1（79 个发行版功能原子，与官方发行树完美双射））、归档与基础工具（`curl`、`7zip--ip7zip` 26.06、`tar--gnu` 1.35、`pkgconf`、`zstd--facebook` 1.5.7、`fmt--fmtlib` 12.1.0、`skia--google` 148.0.0（264 原子，与未拆分构建符号完全对账）等），均严守 `.lua` 零静态值硬编码与按功能点拆分原则。
  - 支持通过 `@port-registry:<scheme>` 将任意 HTTP/HTTPS 服务挂载为远程 Port 源或自托管应用商城。
- **未安装绝不生效 & 依赖了才能使用**：空 Store 启动时活跃插件数为 `0`。所有远程协议（`ssh://`/`ws://`/`adb://`）、远程 Port 注册表（`http://`/`https://`）、构建系统、渠道与领域命令均按需安装进 Store 才生效；任何端口在构建或运行时，只能访问自身声明 `VisibilityClosure` 内精确锁定的插件与工具，执行环境默认隔离（`clean_env = true`），并由 C++20 完整路径单文件白名单硬拦截未注册可执行命令。
- **一等安装模式、通用 `--formal-test` 与五道门安全卸载**：通过 `schema: 2` 将 `modes:`（`source` / `binary` / `external` / `apt` / `apt-llvm` / `dnf` / `brew` / `pacman` / `winget` / `choco` / `conan` 等）与 `features:` 正交分离；内置多词元容错模糊搜索（`gcpkg search`）、多 Store 内省与审计（`artifacts`/`tree`/`files`/`why`/`diff`/`owns`/`explain`/`audit`）、交互式 `--safe` 宿主操作拦截、适用于任意命令的零副作用形式化验证（`gcpkg <cmd> --formal-test`）以及全目录洁净卸载/GC（默认仅清理 Store 投影绝不误删宿主机系统包，显式 `--purge-host` 经五重安全门禁保护）。
- **Store 自包含可执行插件运行时（`gcpkg run`）**：支持编译期/运行期原生 `.so`/`.dylib`/`.dll` 插件（`gcpkg_vtable` v1.2 / `gcpkg_rpc_v1` / `lua_capi` 三种 ABI 模式，支持 `in_process` / `subprocess` / `sandboxed` / `sandboxed_strict` 四档隔离）与本地/远端多 Port 编排，内建全生命周期多路日志捕获与交互式输入焦点切换（`Ctrl+]`）。

---

## 编译与安装

### 编译依赖

仅需：C++20 编译器、CMake >= 3.28、Ninja 或 Make、`pkg-config`、`lua5.4`、`yaml-cpp`。

```bash
# Debian / Ubuntu 安装最小编译依赖
sudo apt-get update
sudo apt-get install -y clang lld cmake ninja-build pkg-config liblua5.4-dev libyaml-cpp-dev

# 编译 gcpkg（ELF 宿主机默认通过 -DGCPKG_USE_LLD=ON 自动优先使用 ld.lld，可设为 OFF 关闭）
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build -j

# 可选：安装到指定前缀（同时安装 bin/gcpkg 与 share/gcpkg/{include/PluginABI.h,lua,plugins,sys-ports,ports}）
cmake --install build --prefix /usr/local
```

验证编译结果：

```bash
./build/bin/gcpkg --version
./build/bin/gcpkg help
./build/bin/gcpkg _host-probe
```

> 在 Windows 上同样支持原生 CMake + C++20 编译（使用 Win32 `CreateProcessW`、Job Object 与 `LockFileEx`），所有路径列表自动使用 `;` 分隔符。

---

## 5 分钟快速上手

### 1. 配置默认 Store

Store 保存下载缓存、源码树、构建目录、安装 prefix、manifest、插件索引与构建日志。建议显式设置一个专用目录：

```bash
gcpkg store set /path/to/gcpkg-store
gcpkg store show
```

之后所有命令默认读写该 Store，也可在任意命令中通过 `--store /other/store` 或环境变量 `GCPKG_STORE` 临时覆盖。

### 2. 浏览与查询端口注册表

通过 `--ports` 同时挂载三个根目录（Linux/macOS 用 `:` 分隔，Windows 用 `;` 分隔，也可多次传 `--ports`）：

```bash
PORTS="./plugins:./sys-ports:./ports"

# 模糊搜索端口（支持拼写容错、多词元匹配、按根目录或已安装过滤与 JSON 输出）
gcpkg search crl --ports "$PORTS"
gcpkg search "llvm clang" --ports "$PORTS"
gcpkg search @store:ssh --root plugins --ports "$PORTS"
gcpkg search --installed curl

# 列出所有可用端口（也可附带模糊过滤词）
gcpkg ports --ports "$PORTS"

# 查看某个端口的元数据、安装模式、特性与版本范围
gcpkg info ports/llvm-project --ports "$PORTS"
gcpkg features ports/curl --ports "$PORTS"
gcpkg versions ports/tar--gnu --ports "$PORTS"

# 静态预览依赖图与决策解释（零脚本执行，空 Store 即可运行）
gcpkg graph ports/tar--gnu --ports "$PORTS"
gcpkg explain ports/curl --ports "$PORTS"

# 全仓静态体检（schema: 2、依赖完整性、行为脚本；可配合 --policy atomic 执行原子化策略校验）
gcpkg check --ports "$PORTS"
```

### 3. 从空 Store 安装与形式化验证第一个端口

直接安装任意端口，`gcpkg` 会自动按拓扑序完成无环自举并安装其全部依赖；在真实落盘前，可先用通用 `--formal-test` 标志进行**零真实副作用的形式化安装与混沌容错测试**：

```bash
# 先执行零副作用形式化验证（内核 Seccomp-BPF/JobObject 封禁子进程，0 真实文件写入）
gcpkg install --formal-test --ports "$PORTS" --all-modes --require-formal-hook --fault-matrix ports/tar--gnu
gcpkg install --formal-test --ports "$PORTS" --fault-matrix plugins/acquire/7zip-archive

# 真实安装（支持 --safe 交互式审计宿主机读写/执行操作，支持 --dry-run 预览）
gcpkg install --ports "$PORTS" ports/pkgconf
gcpkg install --ports "$PORTS" --mode=external ports/curl
gcpkg install --ports "$PORTS" --mode=external ports/llvm-project
gcpkg install --ports "$PORTS" --mode=apt-llvm --allow-host-install ports/llvm-project

# 查看当前 Store 已安装包、共存产物、完整依赖树、反向依赖与全量安全审计
gcpkg list
gcpkg artifacts ports/llvm-project
gcpkg tree ports/pkgconf --files
gcpkg why ports/pkgconf
gcpkg audit all

# 洁净卸载（默认仅清理 Store 内部产物，绝不误删宿主机系统包；支持预览、级联与孤儿回收）
gcpkg uninstall --dry-run ports/pkgconf
gcpkg uninstall ports/pkgconf --cascade --autoremove

# 如需连带清理确实由 gcpkg 经 OS 包管理器新装的宿主包，显式传 --purge-host（先 --dry-run 审计三栏清单）
gcpkg uninstall --purge-host --dry-run ports/curl

# 分层校验 Store 完整性 / 清理孤立缓存与过期租约
gcpkg verify --full
gcpkg gc --dry-run
gcpkg gc --clean-build --registry-cache
```

### 4. 按需安装领域工作流插件

空 Store 仅内置微内核原语命令；需要项目管理、工具链诊断、远程 Store、代理或跨机迁移时，按需安装对应插件即可立即解锁对应子命令（随时可通过 `gcpkg help` 查看当前 Store 已解锁的插件命令）：

```bash
# 解锁项目管理与多仓库工作区命令（new / init / add / remove / set / build / inject / workspace / sync / status / tree）
gcpkg install --ports "$PORTS" plugins/workspace

# 解锁工具链与编译数据库命令（toolchain / triplet / compdb / doctor）
gcpkg install --ports "$PORTS" plugins/toolchain/c-toolchain

# 解锁远程 Store 传输协议（如 ssh://、ws://、adb://）
gcpkg install --ports "$PORTS" 'plugins/store[ssh]'

# 解锁本地重定位与跨机 ABI 迁移命令（relocate / migrate / migrate-info）
gcpkg install --ports "$PORTS" plugins/migrate

# 解锁代理配置与连通性检测命令（proxy）
gcpkg install --ports "$PORTS" plugins/acquire/proxy

# 解锁远程 HTTP Port 注册表与应用商城客户端命令（registry）
gcpkg install --ports "$PORTS" plugins/registry/http
```

---

## 常用工作流命令速查

### 项目开发与依赖注入（需安装 `plugins/workspace`）

```bash
# 创建并配置项目
gcpkg new apps/demo --name=demo
gcpkg add ports/zlib--madler ports/fmt--fmtlib -C apps/demo
gcpkg add github:ocornut/imgui@v1.91.5 -C apps/demo
gcpkg set ports/fmt--fmtlib:shared=true -C apps/demo

# 安装依赖、注入构建系统配置、构建并生成 compile_commands.json
gcpkg install -C apps/demo --ports "$PORTS"
gcpkg inject apps/demo --system=cmake --ports "$PORTS"
gcpkg build apps/demo --ports "$PORTS"
gcpkg compdb apps/demo
```

### 多仓库工作区（需安装 `plugins/workspace`）

```bash
gcpkg workspace new ws --name=my-workspace
gcpkg workspace add -C ws --name=app --url=https://example.com/app.git --system=conan,cmake
gcpkg workspace sync -C ws
gcpkg workspace build -C ws --ports "$PORTS"
gcpkg workspace status -C ws
```

### 可执行插件与多 Store 服务编排（内置微内核命令）

```bash
# 1. 先安装到各自目标 Store（编译期依赖留在构建端，运行期仅保留 runtime_dependencies）
gcpkg install --store ./s_srv --ports "$PORTS:./my-ports" my-service
gcpkg install --store ./s_cli --ports "$PORTS:./my-ports" my-client

# 2. 纯 Store 自包含运行（无需 --ports！支持 --as 实例别名、-o/--opt 局部选项、多路日志落盘与输入焦点控制）
gcpkg run \
  --log-dir ./run-logs --focus cli1 \
  --store ./s_srv my-service --as srv1 -o port=9001 \
  --store ./s_cli my-client  --as cli1 -o host=127.0.0.1 -o port=9001 -- --count 5

# 交互终端运行多个本地/远端端口时，可通过 Ctrl+] 实时查看状态与切换输入焦点：
#   Ctrl+] l (列出端口与等待输入徽标) | Ctrl+] f <alias> / 1..9 / Tab (切换焦点)
#   Ctrl+] b (释放焦点) | Ctrl+] e (向焦点发送 EOF) | Ctrl+] m <alias> (静音日志) | Ctrl+] q (优雅停机)

# 仅启动长驻 service 时自动保持运行直到 Ctrl+C 优雅回收整棵进程组
gcpkg run --store ./s_srv my-service --as srv1 -o port=9001
```

### HTTP 远程 Port 注册表与自托管应用商城（`gcpkg-registry-v1`）

```bash
# 1. 服务端：使用自包含原生 C++ HTTP 服务插件托管任意端口目录（零宿主 Python/Node 穿透）
gcpkg install --ports "$PORTS" plugins/registry/http-server
gcpkg run plugins/registry/http-server -o host=127.0.0.1 -o port=8080 -o root=./my-app-ports

# 2. 客户端：安装 @port-registry:http 插件后，零本地源码树即可搜索、查看并安装远程应用
gcpkg install --ports "$PORTS" plugins/registry/http
gcpkg registry add my-store http://127.0.0.1:8080/v1
gcpkg search my-app
gcpkg info my-app --json
gcpkg install my-app
gcpkg run my-app

# 也可通过 --ports 直接临时挂载远程 HTTP 注册表（POSIX 下自动识别 URI 不会按 : 切碎）
gcpkg --ports http://127.0.0.1:8080/v1 search my-app
```

### 跨机迁移、重定位与远程 Store（需安装 `plugins/store[ssh]` 与 `plugins/migrate`）

```bash
# 审计包的重定位级别与依赖闭包
gcpkg migrate-info
gcpkg migrate-info ports/pkgconf/cli

# 本地 Store 搬家重定位（先 --dry-run 预览）
gcpkg relocate /old/store /new/store --dry-run
gcpkg relocate /old/store /new/store

# 跨机部署纯运行期闭包到远端 SSH Store（两阶段原子提交，0 编译器推送）
gcpkg migrate /local/store ssh://user@host:22/opt/store --pkg=my-service --with-gcpkg

# 直接向远程 Store 安装或运行
gcpkg install --store ssh://user@host:22/opt/store --ports "$PORTS" ports/zlib--madler
gcpkg run --store ssh://user@host:22/opt/store my-service
```

### 工具链、正交目标画像与能力提供者替换

```bash
# 查看工具链与系统状态（需安装 plugins/toolchain/c-toolchain）
gcpkg toolchain
gcpkg doctor

# 正交目标画像交叉编译（os × arch × libc × stdlib × hw）
gcpkg install --ports "$PORTS" \
  --target="os=linux,arch=aarch64,libc=glibc,stdlib=libstdc++" \
  ports/zlib--madler

# 自由替换底层能力提供者（如用自定义插件或 GNU tar / curl-http 替换默认实现）
gcpkg install --ports "$PORTS" \
  --provider @http=plugins/acquire/curl-http \
  --provider @container:tar=plugins/acquire/gnu-tar \
  ports/zlib--madler

# 持久化保存默认 provider 或锁定顶层 CLI 插件版本
gcpkg config provider @http plugins/acquire/curl-http
gcpkg store use plugins/workspace@1.0.0
gcpkg store pin plugins/workspace plugins__workspace-1.0.0-<hash>
```

### 通用零副作用形式化验证（`--formal-test`）与安全审计

```bash
# 适用于任意命令（install / run / uninstall / gc / verify / audit / check / graph 及插件命令）
gcpkg install --formal-test --ports "$PORTS" \
  --if "os=linux,arch=x86_64,libc=musl,stdlib=libc++" \
  --all-modes --require-formal-hook --fault-matrix \
  ports/zig--ziglang

gcpkg uninstall --formal-test --ports "$PORTS" ports/curl
gcpkg verify --formal-test --fault-matrix

# 交互式安全守卫（实时追踪并拦截触碰宿主系统的写/执行/读操作）
gcpkg install --safe --ports "$PORTS" --mode=apt --allow-host-install ports/curl

# 全量 Store 审计（查看 C++20 完整路径白名单、纳管目录、权限矩阵与安全风险）
gcpkg audit all
gcpkg audit bins --json
```

### 离线与代理（需安装 `plugins/acquire/proxy`）

```bash
gcpkg proxy http://proxy.example:3128 -g
gcpkg proxy --check
gcpkg proxy --unset -g
gcpkg install --ports "$PORTS" --offline ports/zlib--madler
```

---

## 文档导航

| 文档 | 内容 |
| --- | --- |
| [docs/CONFIGURATION.md](docs/CONFIGURATION.md) | Store 路径解析、多 `--ports` 挂载、配置文件、`@capability` 提供者替换、活跃槽位锁定与环境变量 |
| [docs/PORTS.md](docs/PORTS.md) | 端口命名规范、`schema: 2` 完整字段（`modes:` / `features:` / `when:`）、原子化生态、数据端口与目录索引 |
| [docs/ATOMIC_GRANULARITY.md](docs/ATOMIC_GRANULARITY.md) | **Port 原子化尺度与第三方库唯一归属宪法**（不可再分单功能点公理、单概念检验、`zstd`/`curl` 源码级正反解剖与第三方零乱放铁律） |
| [docs/PROJECTS.md](docs/PROJECTS.md) | `gcpkg.yaml` 项目清单、依赖声明、传递依赖覆盖、三层端口作用域与 `gcpkg.lock` 锁文件 |
| [docs/MANAGED_WORKSPACES.md](docs/MANAGED_WORKSPACES.md) | 多仓库工作区创建、Git 同步、依赖拓扑构建与状态查看 |
| [docs/BUILD_SYSTEMS.md](docs/BUILD_SYSTEMS.md) | 可插拔构建系统插件（CMake / Meson / GN / Autotools / Make / cc / Cargo / Go / Python / npm 等）、离线门禁与多系统串联 |
| [docs/DEPENDENCY_INJECTION.md](docs/DEPENDENCY_INJECTION.md) | CMake、Meson、GN、Makefile、Env、JSON 与 Conan 依赖注入 |
| [docs/CONAN.md](docs/CONAN.md) | 在项目中显式接入 Conan 渠道并与 CMake 等构建系统串联 |
| [docs/PLUGINS_AND_RUNTIME.md](docs/PLUGINS_AND_RUNTIME.md) | 原生 `.so`/`.dylib`/`.dll` 插件编译与加载、`PluginABI`、隔离模式与 `gcpkg run` 多 Store 编排 |
| [docs/EXTENDING.md](docs/EXTENDING.md) | 手把手编写库/工具/插件/可执行端口、接入新 OS/架构/硬件因子与权限沙箱声明 |
| [docs/TOOLCHAIN.md](docs/TOOLCHAIN.md) | Clang/GCC/MSVC/Zig 解耦驱动、原子化 `ports/llvm-project`（23.1.7）、`compdb` 与交叉编译 |
| [docs/ABI_AND_MIGRATION.md](docs/ABI_AND_MIGRATION.md) | 多轴 ABI 代数、正交目标画像、Gate 1/2 冲突门禁、`page_size` 与 4 级迁移状态机 |
| [docs/BOOTSTRAP_AND_MIGRATION.md](docs/BOOTSTRAP_AND_MIGRATION.md) | 空 Store 冷启动自举路径、`provider_stack`、包级隔离投影、重定位与跨机部署 |
| [docs/REMOTE_AND_EMBEDDED.md](docs/REMOTE_AND_EMBEDDED.md) | 远程 Store 通信（`ssh`/`ws`/`adb`/`cas`）、两阶段提交、嵌入式 Linux 与裸机 MCU 烧录/调试 |
| [docs/PROXY.md](docs/PROXY.md) | 代理配置优先级、凭据零泄漏与自动脱敏、连通性预检 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | C++20/Lua 微内核设计（13+25 文件）、三层身份与三正交边、封印 `_ENV`、全时白名单与 Store 布局 |
| [docs/FORMAL_VERIFICATION.md](docs/FORMAL_VERIFICATION.md) | 通用 `--formal-test` 零副作用形式化验证、Seccomp-BPF/JobObject 隔离、虚拟模拟器、10 类混沌故障与 `E_UNREGISTERED_EXECUTABLE` 白名单 |
| [docs/REQUIREMENTS_AND_PRINCIPLES.md](docs/REQUIREMENTS_AND_PRINCIPLES.md) | 核心工程宪法、六条架构红线、`ports/curl` 尺度功能点原子化铁律、零 Lua 静态数据与安全沙箱规范 |
| [docs/ENGINEERING_AUDIT_STANDARD.md](docs/ENGINEERING_AUDIT_STANDARD.md) | 工程审计规程、迭代探查收敛、形式化边界证明与 9 道提交前自动化门禁 |
| [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) | 全量结构化错误码速查（`E_*`）、内省诊断命令与常见问题排查 |

---

## 仓库结构

```text
Source/Core/       C++20 微内核（13 文件：Lua 5.4 VM/多 VM 调度、PluginABI v1.2、完整路径白名单、Seccomp-BPF/JobObject 隔离、OS 锁、YAML/JSON/SHA-256）
lua/               Lua 5.4 微内核（25 文件：port、graph、bus、abi、features、formal、sim_env、safety、inspect、sandbox、store、plugins、runner、cli、version 等）
plugins/           纯扩展能力插件根（110 个：binfmt、os、arch、runtime、hw、profiles、acquire、vcs、toolchain、systems、channels、policy、store、registry、relocate、migrate、sandbox、io、ipc、flash、workspace 等）
sys-ports/         OS / 内核 / 硬件 / 驱动边界与包管理器 CLI 薄封装根（10 个活跃 *-cli，随生态按需扩展）
ports/             上游软件本体根（按 docs/ATOMIC_GRANULARITY.md 不可再分单功能点尺度持续逐家族重建与真机编译验收）
examples/          可直接构建的完整示例项目
tests/             9 道 CI 门禁、形式化边界证明（19/19 Q.E.D.）、C++20 真机验收与合约测试套件
docs/              用户手册、架构文档与工程审计规范
```

---

## 开源协议

本项目采用 **[BSD Zero Clause License (0BSD)](LICENSE)**——允许任何个人与组织免费、无限制地使用、复制、修改、合并、发布、分发与商用，无署名或传染性限制。
