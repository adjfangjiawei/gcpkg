# 自举依赖、工具解析与 Store 迁移指南

本文档定义 `gcpkg` 在新机器上的**最小宿主机启动依赖**（包含运行 `gcpkg` 本体与构建应用级 C/C++ 库所需的最小集合）、**核心工具解析优先级与日志溯源**、**Port 作用域（`store` 与 `system`）**以及 **Store 跨机迁移与重定位**。

---

## 1. 最小宿主机启动依赖

`gcpkg` 的核心原则是**最小化宿主机可信基（TCB）**：除少量操作系统原生基础原语外，构建工具链、归档/网络/补丁工具及所有第三方依赖均由 `gcpkg` 自身在 store 内自举并管理，以保证跨机器构建的确定性。

### 1.1 运行预编译 `gcpkg` 二进制

| 类别 | 最小要求 | 说明 |
| --- | --- | --- |
| 操作系统基础运行库 | C/C++ 标准运行库（如 glibc / libstdc++） | 若分发静态链接版 `gcpkg` 则仅需内核 ABI |
| 下载 / 校验 / 解压 | **无需宿主机 `curl`、`tar`、`unzip`、`sha256sum`** | `gcpkg` 二进制内置极简自举三件套（`libcurl`、`libarchive`、OpenSSL `EVP_sha256`） |

### 1.2 从源码编译 `gcpkg` 本体

| 依赖 | 最低版本 / 要求 | 说明 |
| --- | --- | --- |
| C++ 编译器 | 支持 C++20（推荐 Clang 20+） | 编译 `Source/Core` 与 `Source/Intercept` |
| 构建工具 | CMake >= 3.28、Ninja 或 Make、`pkg-config` | 生成并构建 `gcpkg` 二进制 |
| 必需链接库 | `lua5.4`、`yaml-cpp` | 嵌入式 Lua 引擎与 YAML 解析 |
| 推荐内置自举库（默认开启） | `libarchive`、`libcurl`、`libcrypto`（OpenSSL） | 对应 CMake 选项 `GCPKG_BUILTIN_ARCHIVE`、`GCPKG_BUILTIN_HTTP`、`GCPKG_BUILTIN_SHA256` |

### 1.3 使用 `gcpkg` 构建一个应用级 C/C++ 库的最小宿主机依赖

当用户希望在一台干净机器上用 `gcpkg` 构建并链接应用级 C/C++ 库（如网络、加密、压缩、GUI、多媒体、数值计算等库）时，宿主机与 `gcpkg` store 的职责边界如下：

| 层级 | 最小依赖项 | 来源 | 说明 |
| --- | --- | --- | --- |
| **宿主机最小必备** | POSIX Shell（`/bin/sh`）及核心文件命令（`mkdir`/`cp`/`mv`/`rm`/`ln`/`chmod`） | 宿主机 OS | 执行构建脚本与安装阶段文件操作 |
| **宿主机最小必备** | 宿主机 C 运行库与内核/系统头文件（如 Linux `libc` + `linux-headers`，macOS SDK，Windows SDK/UCRT） | 宿主机 OS | 提供操作系统 ABI、系统调用与线程原语 |
| **宿主机或自举提供** | C/C++ 编译器与链接/归档器（`clang`/`clang++`/`lld`/`ar`） | 宿主机预装，或由 `gcpkg install llvm`（二进制模式）自举 | `gcpkg` 默认策略为 Clang；未预装时可直接使用 `llvm` 统一 port |
| **由 `gcpkg` store 自举管理** | `cmake`、`ninja`、`meson`、`pkgconf`、`tar`、`curl`、`patch`、`patchelf`、`nasm`、`python`、`perl`、`git`、`rust`、`golang`、`nodejs`、`zig` 等 | `ports/<tool>`（安装于 `$GCPKG_STORE/pkg/`） | 无需依赖宿主机发行版自带版本；不同版本与源码/二进制变体可在 store 内共存 |

> **极简原则**：`gcpkg` C++ 二进制**只内置完成首个 port 自举所需的最小三件套**（下载、校验、解压），不将 `cmake`、`git`、`patchelf` 等工具塞进本体；所有构建工具均以普通 port 形式在 store 内受控管理。

---

## 2. 核心工具解析优先级与构建日志溯源

### 2.1 三级可插拔工具解析优先级

下载、解压与重定位工具（`tar`、`curl`、`unzip`、`patch`、`patchelf`、`xz`、`zstd`、`bzip2` 等）由 `core-ports/plugins/source-acquire/` 与 `core-ports/plugins/recipe-engine/tools.lua` 通过 `gcpkg.providers` 按以下顺序动态调度（任意工具均可通过替换对应工具链提供者插件自由更换，无需修改微内核）：

1. **Store 内 `gcpkg` 管理的工具 port（最高优先级）**：若 `$GCPKG_STORE/pkg/toolchains__<tool>-*/bin/<tool>`（或 `<tool>-*`）存在，始终优先使用（用户可通过 `gcpkg install tar` / `curl` / `patchelf` 自由锁定工具版本与变体）。同时自动将 store 内核心工具 `bin/` 前置到 `PATH`，保证 `tar` 调用的 `xz`/`zstd`/`bzip2` 同样来自 store；归档解压器内置魔数探测（支持无扩展名的 GitHub `codeload` 归档）。
2. **可插拔内置自举提供者（第二优先级）**：在 store 尚未安装对应工具 port 的首次自举阶段，由工具链插件（如 `core-ports/toolchains/tar--gnu/builtin_archive.lua`、`curl--curl`）调用 C++ 自举原语在进程内完成下载、SHA-256 校验与 `.tar.*`/`.zip` 解压，不调用宿主机命令。
3. **宿主机 `PATH`（兜底）**：仅在前两者均不可用或用户显式设置 `GCPKG_USE_EXTERNAL_TAR=1` / `GCPKG_USE_EXTERNAL_CURL=1` 时使用。

### 2.2 构建日志中的工具与命令溯源

每次 port 安装与项目构建都会将完整执行记录写入 `<store>/logs/<key>.log`，日志中明确记录**工具来源、实际可执行文件路径、工作目录与完整脱敏命令行**：

```text
[gcpkg:tool] download source=builtin:libcurl path=/path/to/gcpkg url=https://... dest=...
[gcpkg:tool] extract source=store:tar-1.35 path=/path/to/store/pkg/tar-1.35/bin/tar format=tar
[gcpkg:exec] tool=/path/to/store/pkg/tar-1.35/bin/tar
+ /path/to/store/pkg/tar-1.35/bin/tar -xf ... -C ... --strip-components=1 ...
[gcpkg:exec] tool=/usr/bin/cmake cwd=/path/to/store/build/foo-1.0
+ cmake -S ... -B ... -DCMAKE_INSTALL_PREFIX=...
```

所有 URL / 代理中的用户名密码在写入日志前均由 `exec.redact` 自动脱敏为 `***@`。

---

## 3. Port 作用域（`store` vs `system`）与跨机迁移

### 3.1 作用域声明与自动分类

每个已安装 port 的 manifest（`<store>/manifest/<key>.json`）都会记录 `scope`、`system_effects` 与 `relocation` 字段：

| `scope` | 含义 | `relocation.strategy` | 迁移行为 |
| --- | --- | --- | --- |
| `"store"`（默认） | 构建与安装行为严格限定在 `<store>/pkg/<key>` 内，不改动宿主机系统文件 | `copy`（纯头文件/元包/数据）<br>`rewrite-prefix`（含内嵌 prefix 的 `.pc`/`.cmake`/`.la`/脚本）<br>`patchelf`（含 ELF 可执行文件或 `.so` 共享库） | 可直接导出并迁移到新机器/新路径，运行 `gcpkg relocate` 完成路径重写与 ELF `RPATH` 修复 |
| `"system"` | 影响宿主机系统目录（如 `/etc`、udev/systemd 规则、系统包管理器）或绑定宿主机外部 SDK（如 `nvidia`、`cann`、`tar[apt]`、`rust[binary]`） | `reinstall` | **禁止盲目拷贝**；迁移到新机器时必须重新安装或重新探测宿主机环境 |

在自定义 `build.lua` 中，若端口触及系统路径，应显式声明：

```lua
scope = "system",
system_effects = { "/etc/udev/rules.d/99-example.rules" },
```

也可以在 `build(ctx)` 返回的 `exports` 表中按特性动态覆盖（例如 `rust` 的 `standalone` 特性返回 `scope = "store"`，而 `binary` 特性为 `scope = "system"`）。

### 3.2 迁移粒度、跨机 SSH 迁移与直接远程安装

`gcpkg` 区分四种常见迁移与部署粒度，覆盖同机重定位、A 机到 B 机 SSH 迁移以及直接以远端 SSH 目录作为 Store 安装：

| 场景 | 命令与关键参数 | 说明 |
| --- | --- | --- |
| **查看作用域与策略** | `gcpkg migrate-info [PORT]` | 列出每个已安装包是 `store` 可迁移还是 `system` 需重装 |
| **同机/离线拷贝重定位** | `gcpkg relocate /old/store /new/store` | 重写 manifest、`.pc`/`.cmake`/`.la`/脚本前缀，并用 `patchelf` 修复 ELF `RPATH`/`RUNPATH` |
| **全量跨机 SSH 迁移** | `gcpkg migrate /local/store ssh://user@host[:port]/remote/store` | 在本地临时暂存区完成前缀重写与 `patchelf`，通过 `tar \| ssh` 流式推送至 B 机 |
| **按包/子图细粒度迁移** | `gcpkg migrate /local/store ssh://user@host/remote/store --pkg=qhull-cli [--no-deps]` | 仅迁移指定包及其**运行期**传递依赖闭包（自动排除 `build_deps` 编译期依赖，并同步重写 `native_plugin.path`；加 `--no-deps` 仅迁移指定包本身） |
| **连同 `gcpkg` 本体一并迁移** | `gcpkg migrate ... --with-gcpkg [--no-ports] [--with-src]` | 同步打包 `bin/gcpkg`、`bin/gcpkg-intercept`、非 glibc 共享库（并写入 `$ORIGIN/../lib/gcpkg` RPATH）、`share/gcpkg/lua/`（以及默认携带的 `ports/`；加 `--no-ports` 仅迁移引擎，加 `--with-src` 附带源码供远程 `clangd` 跳转） |
| **从远端 SSH 拉回本机** | `gcpkg migrate ssh://user@host/remote/store /local/store` | 通过 `ssh tar \| tar` 拉取并自动重定位为本地路径 |
| **直接安装到远端 SSH Store** | `gcpkg install foo --store ssh://user@host[:port]/remote/store` | 在本机暂存 Store（默认 `$GCPKG_LOCAL_STAGE_STORE` 或 `$GCPKG_STORE`）完成构建后，自动按远端路径完成重定位并增量推送该包及其依赖至远端 Store |

对于选中集合中包含的 `scope=system` 包（如 `tar[apt]`、宿主机外部 SDK），迁移不会盲目拷贝，而是自动在目标 Store 根目录生成：
- `REINSTALL_SYSTEM_PORTS.txt`：需在目标机器重装的系统级包清单及其 `system_effects`；
- `reinstall-system-ports.sh`：可在目标机器直接执行的重装脚本。

```bash
# 1. 查看迁移审计报告
gcpkg migrate-info
gcpkg migrate-info tar

# 2. 试运行（仅输出迁移与重装计划，不修改或传输文件）
gcpkg migrate /srv/storeA ssh://ops@hostB:22/opt/storeB --pkg=qhull-cli --with-gcpkg --dry-run

# 3. 细粒度跨机迁移（仅迁移 qhull-cli 及其依赖 + 可独立运行的 gcpkg 本体，指定私钥）
gcpkg migrate /srv/storeA ssh://ops@hostB:22/opt/storeB \
    --pkg=qhull-cli --with-gcpkg --no-ports --ssh-key=~/.ssh/id_ed25519

# 4. 直接把目标 Store 设为另一台机器的 SSH 地址执行安装
gcpkg install quickjs-cli --store ssh://ops@hostB:22/opt/storeB --ports ./ports

# 5. 同机路径变更或离线硬盘拷贝后的本地重定位
gcpkg relocate /old/path/gcpkgstore /new/path/gcpkgstore
```

SSH 认证支持 `ssh-agent`、`--ssh-key=FILE` / `GCPKG_SSH_KEY` 与附加参数 `GCPKG_SSH_OPTS`。建议在 Store 中安装 `gcpkg install patchelf` 与 `gcpkg install tar`，使重定位与流式传输优先使用 Store 管理的工具。

---

## 4. 跨平台系统包管理器支持

对于需要对接操作系统原生包管理器的工具或系统依赖（均自动标记 `scope = "system"`、`strategy = "reinstall"`），由 `core-ports/channels/` 下的各渠道插件与 `core-ports/plugins/recipe-engine/channels.lua` 统一调度：

| 平台 | 支持的后端 | 自动识别顺序（`syspkg:`） |
| --- | --- | --- |
| **Linux** | `apt`、`dnf`、`pacman`、`apk`、`zypper`、`nix`、`brew` | `apt` -> `dnf` -> `pacman` -> `apk` -> `zypper` -> `nix` -> `brew` |
| **macOS** | `brew`（Homebrew，自动识别 `/opt/homebrew` 与 `/usr/local`）、`macports`、`nix` | `brew` -> `macports` -> `nix` |
| **Windows** | `winget`、`scoop`、`choco`（Chocolatey）、`pacman`（MSYS2） | `winget` -> `scoop` -> `choco` -> `pacman` |
| **FreeBSD** | `pkg`、`nix` | `pkg` -> `nix` |

使用示例：

```bash
# 查看本机可用的全部后端
gcpkg backends

# 在统一工具 port 上选择源码、二进制或各平台系统包模式（变体在 store 内共存）
gcpkg install tar                     # 默认：GNU tar 源码编译（scope=store）
gcpkg install tar --feature=binary    # 独立二进制入库（scope=store）
gcpkg install tar --feature=system    # 自动适配当前 OS 包管理器（scope=system）
gcpkg install tar --feature=apt       # Linux apt（scope=system）
gcpkg install tar --feature=brew      # macOS Homebrew（scope=system）
gcpkg install tar --feature=winget    # Windows winget（scope=system）
```
