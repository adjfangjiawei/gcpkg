# Port 目录与 `schema: 2` 规范（Ports）

`gcpkg` 当前纯净活跃仓库提供 **678 个**规范 `schema: 2` 端口，分布在三个职责正交的根目录中：
- **`plugins/`（110 个）**：纯能力插件（二进制格式解析、OS/架构/运行时/硬件因子、获取与压缩、VCS、工具链驱动与编译拦截器、构建系统、策略校验 `policy/atomic`、渠道、Store 协议、远程注册表、重定位、迁移、沙箱、工作区等）；
- **`sys-ports/`（10 个活跃 OS 包管理器 CLI 薄封装，随生态按需扩展）**：OS、内核与硬件驱动边界系统库及各平台包管理器 CLI 薄封装（`apt-cli`/`dnf-cli`/`pacman-cli`/`apk-cli`/`zypper-cli`/`pkg-cli`/`brew-cli`/`winget-cli`/`scoop-cli`/`choco-cli`）；
- **`ports/`（558 个活跃功能点原子端口）**：9 个按 `ports/curl` 功能点尺度重建的核心上游软件家族（`llvm-project` 23.1.7、`7zip--ip7zip` 26.06、`gcc--gnu` 16.2.0、`winsdk--microsoft` 10.0.28000.3231、`zig--ziglang` 0.17.1、`tar--gnu` 1.35、`msvc--microsoft` 19.44.35230、`curl`、`pkgconf`）。

---

## 1. 命名规范与查询命令

端口采用**库名优先的任意深度树形 ID**：`<root>/<pkg>[--<owner>][/<subport>...]`。
- 常见顶级生态（如 `ports/abseil/strings`、`ports/ffmpeg/avcodec`、`ports/openssl/crypto`、`ports/llvm-project/llvm/support`、`ports/curl`）直接使用简洁包名；
- 存在同名歧义的开源库带上仓库所有者后缀（如 `ports/zlib--madler`、`ports/fmt--fmtlib`、`ports/sokol--floooh/gfx`、`ports/zstd--facebook`）；
- 经典短名可通过 `ports/aliases.yaml` 显式映射，但 `manifest` 与 `gcpkg.lock` 始终记录规范全路径 ID。

### 常用查询、模糊搜索、安装与洁净卸载命令

```bash
PORTS="./plugins:./sys-ports:./ports"

# 多词元容错模糊搜索（覆盖 ID、别名、@capability 与描述，支持拼写容错与子序列匹配）
gcpkg search crl --ports "$PORTS"
gcpkg search "llvm clang" --ports "$PORTS"
gcpkg search ltbl --limit 5 --ports "$PORTS"
gcpkg search @store:ssh --root plugins --ports "$PORTS"
gcpkg search --installed curl --json

# 列出全部已发现端口（可带模糊过滤词与 --root plugins|sys-ports|ports）
gcpkg ports --ports "$PORTS"
gcpkg ports llvm --root ports --ports "$PORTS"

# 全仓静态校验（schema、行为 Lua、依赖可达性、无环；可叠加 --policy atomic 执行原子化策略门禁）
gcpkg check --ports "$PORTS"

# 查看端口详细信息、安装模式、特性开关与版本范围（拼写错误自动给出 Top-5 "Did you mean" 建议）
gcpkg info ports/llvm-project --ports "$PORTS"
gcpkg features ports/curl --ports "$PORTS"
gcpkg versions ports/tar--gnu --ports "$PORTS"

# 静态展开依赖图与规划解释（零脚本执行）
gcpkg graph ports/tar--gnu --ports "$PORTS"
gcpkg explain ports/curl --ports "$PORTS"

# 零副作用形式化验证与真实安装
gcpkg install --formal-test --ports "$PORTS" --all-modes --require-formal-hook --fault-matrix ports/tar--gnu
gcpkg install --ports "$PORTS" ports/pkgconf
gcpkg install --ports "$PORTS" --mode=apt-llvm --allow-host-install ports/llvm-project

# 多 Store 共存内省、依赖树、反向依赖、文件归属与全量审计
gcpkg artifacts ports/llvm-project
gcpkg tree ports/pkgconf --files
gcpkg why ports/pkgconf
gcpkg owns pkgconf
gcpkg audit all

# 洁净卸载（完整清理 pkg/src/build/compdb/logs/manifest/pins；默认受反向依赖与活跃租约保护）
gcpkg uninstall --dry-run ports/pkgconf
gcpkg uninstall ports/pkgconf --cascade --autoremove
gcpkg uninstall ports/pkgconf --all --keep-src --keep-logs

# OS 渠道包安全连带卸载宿主包（经五重安全门禁保护，绝不误删宿主机原有包或共享包）
gcpkg uninstall --purge-host --dry-run ports/curl
gcpkg uninstall --purge-host ports/curl

# 带租约保护的全目录垃圾回收（含清理过期死 PID 租约与远程注册表物化缓存）
gcpkg gc --dry-run
gcpkg gc --prune --clean-build --cache --registry-cache
```

---

## 2. 统一 `schema: 2` 文件契约

每个端口目录必须严守**静态数据全归 `.yaml`、主动行为全归 `.lua`（`.lua` 零静态值硬编码）**：

| 文件 | 适用范围 | 职责 |
| --- | --- | --- |
| `features.yaml` | 所有端口（必填） | 唯一静态元数据真源：版本、`outputs:`、模式（`modes:`）、三类正交依赖（`build_dependencies` / `consume_dependencies` / `runtime_dependencies`）、延迟宿主契约（`runtime_contracts:`）、特性（`features:`）、条件谓词（`when:` / `host_when:`）、提供能力（`provides:`）、最小权限（`permissions:`） |
| `build.lua` | 所有端口（必填） | 实现 `resolve_inputs(ctx)`、`build(ctx)` 与 `formal_install(ctx)`，定义如何获取、构建、投影并支持零副作用形式化验证 |
| `use.lua` | 库 / 工具 / 数据 / 系统边界端口 | 主动实现双契约 `consume(ctx, env, manifest)`（开发消费）与 `activate(ctx, env, manifest)`（运行激活），二者独立权限、绝不共享可变 `env` 表 |
| `plugin.lua` | `plugins/*` 能力插件 | 实现 `init(scope, manifest)`（暴露 `api`/`services`/`hooks`/`commands`/`abi_axes`/`formal_env_policy`）与深度行为模拟验证 `formal_verify(vctx)` |
| `run.lua` | `executable: true` 可执行端口 | 实现 `run(ctx)`，安装时不可变落盘至 Store 供 `gcpkg run` 自包含执行 |
| `facts.yaml` / `atoms.yaml` / `platform_macros.yaml` | 静态数据表 | 外置所有版本号、URL、SHA-256、依赖端口 ID、二进制名表、原子源码清单、渠道映射与分层平台宏，彻底杜绝 `.lua` 硬编码静态值 |

> 缺少 `build.lua` 或缺少 `use.lua` / `plugin.lua` / `run.lua` 行为脚本的纯配置清单端口会被 `gcpkg check` 以 `E_PORT_MISSING_BEHAVIOR_LUA` 拦截。

---

## 3. 一等 `modes:` 与 `features:` 正交声明

`schema: 2` 将**如何获取/安装本端口（`modes:`）**与**启用哪些功能特性（`features:`）**明确分离。这样选择 `mode=apt` 或 `mode=external` 时不会拉取源码包、也不会牵连编译器与源码级编译依赖。

```yaml
schema: 2
port: ports/curl
version: "8.13.0"
version_range: "8.0.0..13.99.99"
license: "curl"
homepage: "https://curl.se"
description: "Command line tool and library for transferring data with URLs"
abi_surface: c
default_mode: source

modes:
  source:
    source:
      url: "https://curl.se/download/curl-8.13.0.tar.xz"
      sha256: "4a093979a3c2d02de2fbc00549a32771007f2e78032c6faa5ecd2f7a9e152025"
      strip: 1
    build_dependencies:
      - "plugins/acquire/http-tar"
      - "plugins/systems/cmake"
      - "plugins/toolchain/c-toolchain"
      - "plugins/recipe"
    runtime_dependencies:
      - "ports/zlib--madler"
    supports_features: "*"

  external:
    scope: system
    portable: false
    mutates_host: false
    build_dependencies: ["plugins/channels/external"]
    runtime_dependencies: []
    probe:
      binaries: ["curl"]
      version_cmd: ["curl", "--version"]
      version_pattern: "curl ([%d%.]+)"

  apt:
    when: { os: "linux" }
    scope: system
    portable: false
    mutates_host: true
    build_dependencies: ["plugins/channels/apt"]
    runtime_dependencies: []
    channel:
      provider: "plugins/channels/apt"
      package: "libcurl4-openssl-dev"
      provides_features: ["openssl", "zlib", "http2", "ipv6"]

features:
  static:
    default: true
    conflicts: ["shared"]
    args: ["-DBUILD_SHARED_LIBS=OFF"]
  shared:
    default: false
    conflicts: ["static"]
    args: ["-DBUILD_SHARED_LIBS=ON"]
  openssl:
    default: true
    group: "tls"
    runtime_requires: ["ports/openssl/ssl"]
    args: ["-DCURL_USE_OPENSSL=ON"]
  mbedtls:
    default: false
    group: "tls"
    runtime_requires: ["ports/mbedtls--armmbed/tls"]
    args: ["-DCURL_USE_MBEDTLS=ON"]
  http2:
    default: false
    runtime_requires: ["ports/nghttp2"]
    args: ["-DUSE_NGHTTP2=ON"]
```

### 关键字段速查

| 字段 | 作用 |
| --- | --- |
| `modes.<m>.source` | 源码或预编译包获取描述（`url`、`sha256`、`strip`、`extract_paths`、`vcs`/`repo`/`rev`） |
| `modes.<m>.build_dependencies` | 仅在构建宿主（`host_profile`）生效的构建工具、构建系统、代码生成器与编译期插件（支持 `profile: target`、`output:`、`visibility:`、`as:`） |
| `modes.<m>.consume_dependencies` | 下游开发消费期仍需保留的头文件/静态库依赖（受开发 GC 保护，构建发布期自动物化其传递 `runtime` 依赖，不随 `DeployClosure` 搬运） |
| `modes.<m>.runtime_dependencies` | 随目标产物进入目标环境（`target_profile`）与远程部署闭包的运行期依赖 |
| `modes.<m>.runtime_contracts` | 唯一延迟宿主契约入口（如 `{ id: "@gpu-driver", requirements: { api: "cuda", min_driver: "550" } }`），允许无 GPU 构建机编译、部署到目标机本机落盘 `HostBinding` |
| `outputs` | 可选多输出列表（如 `["runtime", "development", "tools"]`，缺省 `["default"]`），各输出独立计算 `OutputKey` 并可独立卸载 |
| `modes.<m>.provider_overrides` | 节点级 `@capability` 替换（如 `compiler_policy: gcc-only` 端口将 `@c-driver` 覆写为 `plugins/toolchain/drivers/gcc`） |
| `modes.<m>.when` / `host_when` | 通用目标/宿主特征谓词（支持等值、`in`、`not`、`all`、`any`、`gte`/`lte`/`lt`/`gt`，如 `{ posix: true }`、`{ os: "android", api_level: { gte: 24 } }`） |
| `modes.<m>.channel.provides_features` | 声明非源码渠道实际提供的特性集合；请求未提供特性时静态报 `E_MODE_MISSING_FEATURE` |
| `features.<f>.group` / `groups:` | 1-of-N 互斥特性组（无需手写两两 `conflicts`） |
| `features.<f>.implies` | 启用 `<f>` 时自动联动启用的特性 |
| `features.<f>.build_requires` / `runtime_requires` | 按特性引入条件编译期或运行期依赖 |
| `features.<f>.args` / `defines` / `env` | 传给构建系统的参数、预处理器宏与环境变量 |
| `exports_link_artifacts` | 设为 `false` 标记纯工具/CLI/可执行节点，不进入消费方链接闭包收敛 |
| `provides` | 声明对外提供的虚拟能力（支持带特征集合的对象 `{ cap: "@pdf", traits: ["render_png", "text_bbox"] }`） |
| `permissions` | 声明最小沙箱权限（`fs_read`、`fs_write`、`exec`、`net`、`env_read`、`secrets`、`isolation`、`allow_external_symlink`） |
| `executable` / `run_mode` / `stdin_mode` | 可执行端口标识、运行模式（`task` \| `service`）与输入模式（`none` \| `line` \| `interactive` \| `pty`） |
| `metadata` | 可选不透明展示元数据（供 HTTP 应用商城展示 `display_name`、`icon_url`、`categories`、`tags`、`screenshots`） |

---

## 4. 活跃功能点原子化家族（以 `ports/curl` 为尺度）

所有活跃软件家族均直接参照 `ports/curl`（如 `ports/curl/rand`、`ports/curl/parsedate`、`ports/curl/cookie`）的**内聚功能点尺度**拆分为独立原子子包（不教条执着于绝对文件数，严禁编号假桶 `*-1`/`*-2`、`*-misc` 垃圾桶、vendored 第三方副本及上游顶层 `./configure` / 根级 `CMakeLists.txt`），且 `.lua` 中**零静态值硬编码**，全部统一产出 `VERSION`/`SOVERSION`、纯相对 `$ORIGIN`/`@loader_path` RPATH、带防重入守卫的纯相对 `*Config.cmake`（含 `IMPORTED_SONAME`）与 `${pcfiledir}/../..` `.pc` 文件：

| 活跃家族 | 当前版本 | 原子端口数 | 核心模式与覆盖特性 |
| --- | --- | :---: | --- |
| **`ports/llvm-project/`** | `23.1.7` | **141** | `external`、`binary`、官方声明式 **`apt-llvm`**（`https://apt.llvm.org/`，受 `allow_host_install` 与边界 79 保护）、`source`（85 节点无环 DAG，含 L0 `llvm/config` + `clang/config`、分层 TableGen、`llvm/*`/`clang/*`/`lld/*`/`compiler-rt/*`/`libcxx` 等）及 10 个 OS 渠道 |
| **`ports/7zip--ip7zip/`** | `26.06` | **83** | 100% 源码覆盖守恒（320/320 POSIX `7zz` 源文件，0 重复、0 vendored `Blake2s.c`/`Xxh64.c` 经声明式 Patch 解耦），支持 `external` / `binary` / `source` 与 OS 渠道 |
| **`ports/gcc--gnu/`** | `16.2.0` | **58** | 按真实编译器前端/中间层/后端/运行库（`libgcc`/`libstdc++`/`libgomp`/`libgfortran` 等）拆分，支持 `external`、`source` 与多 OS 渠道 |
| **`ports/winsdk--microsoft/`** | `10.0.28000.3231` | **56** | 完整覆盖 UCRT / UM / Shared / WinRT / DirectX / 签名与调试工具功能点，支持非外部 **`binary`（NuGet Store 布局）**、`winget`、`choco` 与 `external` 多安装方式 |
| **`ports/zig--ziglang/`** | `0.17.1` | **52** | 覆盖编译器核心、`std-*` 标准库功能点与 `compiler-rt`/`ubsan-rt`/`musl`/`mingw` 交叉运行库，支持 `external`、`binary`、`source` 与 OS 渠道 |
| **`ports/tar--gnu/`** | `1.35` | **51** | 覆盖归档格式、压缩过滤器、`gnulib` 功能点与 CLI，支持 `external`、`source` 与多 OS 渠道 |
| **`ports/msvc--microsoft/`** | `19.44.35230` (VS `17.14.46`) | **49** | 覆盖 `cl`/`link`/`lib`/STL/VCRuntime/ATLMFC/AddressSanitizer 等功能点，支持非外部 **`binary`（Store 布局）**、`winget`、`choco` 与 `external` 多安装方式 |
| **`ports/curl/`** | `8.13.0` | **48** | **全仓功能点原子化权威标杆**（`rand`/`parsedate`/`cookie`/`vauth-*`/`proto-*`/`vtls`/`libcurl`/`cli`），支持 `source`、`external`、`apt` 等模式 |
| **`ports/pkgconf/`** | `2.4.3` | **20** | 覆盖 `libpkgconf` 各功能点原子与 `cli`，支持经 `plugins/systems/cc` 直接无 CMake 编译 |

> 其余 C/C++ 应用与系统库生态将随插件验证进度按 `ports/curl` 同一真实上游源码分析标准逐家族清洁重建（随时运行 `gcpkg ports --ports ./plugins:./sys-ports:./ports` 查看当前仓库实时端口目录）。

---

## 5. 可重定位数据端口与外部 SDK

### 可重定位数据端口

针对需要证书、时区、字体与国际化数据的无头浏览器、PDF 引擎与编辑器，`ports/` 提供一等数据端口，均通过各自的 `use.lua` 在运行期主动激活，避免穿透宿主 `/etc/ssl` 或 `/usr/share/fonts`：

| 端口 | 作用 | `use.lua` 行为 |
| --- | --- | --- |
| `ports/ca-certificates` | Mozilla/CA 根证书束 | 在运行环境中设置 `SSL_CERT_FILE` / `CURL_CA_BUNDLE` 指向 Store 相对证书文件 |
| `ports/tzdata` | IANA 时区数据库 | 设置 `TZDIR` 指向 Store 内时区目录 |
| `ports/noto-fonts` | 开源多语种字体集 | 注册字体目录供 `fontconfig-data` 聚合 |
| `ports/fontconfig-data` | Fontconfig 运行配置 | 在每实例 `ctx.instance_dir` 内聚合全部已安装字体端口，动态生成专属 `fonts.conf` 并设置 `FONTCONFIG_FILE` |
| `ports/icu-data` | ICU 区域与字符集数据 | 设置 `ICU_DATA` 指向 Store 内 `.dat` 路径 |

### GPU 与外部 SDK 拆分

- **`sys-ports/nvidia-driver`**：宿主机 NVIDIA 驱动只读探测（默认 `[probe]` 仅探测不修改宿主机，`[install]` 默认关闭），注册 `cuda` 硬件 ABI 轴，作为 GPU 可执行插件的 `runtime_dependencies`。
- **`ports/cuda-toolkit--nvidia`**：CUDA 编译工具链（`nvcc` 与头文件，仅用于编译 `.cu` 的 `build_dependencies`）；子包 `ports/cuda-toolkit--nvidia/cudart` 提供轻量运行期 `libcudart`。
- **`ports/nv-codec-headers--ffmpeg`**：纯头文件库，作为 `ffmpeg/avcodec[cuvid]` 的 `build_dependencies`，可在无 GPU 的 CPU 构建机上编译硬解支持。

---

## 5.5 远程 HTTP Port 注册表与应用商城（`@port-registry:<scheme>`）

任意端口目录树均可通过标准 `gcpkg-registry-v1` HTTP 协议托管为远程端口源或自托管应用商城，微内核本身零 HTTP 硬编码，由可插拔协议插件 `plugins/registry/http`（客户端）与 `plugins/registry/http-server`（原生 C++ 服务端）提供：

- **两阶段按需物化**：`search` / `info` / `features` / `graph` 仅读取轻量目录并按需懒拉候选节点的 `features.yaml`（零 `build.lua` 下载）；仅在 `install` 选中目标节点后才拉取 `files[]` 与祖先 `family_files[]`（如 `../_common.lua`）至 `<store>/cache/registries/<reg_hash>/tree/<definition_sha256>/` 规范目录树并严格执行 `E_PORT_MISSING_BEHAVIOR_LUA` 与 SHA-256 校验；
- **五重安全防线**：非回环默认强制 HTTPS（`E_REGISTRY_INSECURE_HTTP`，可显式 `--allow-insecure-registry` 放行）、逐文件 SHA-256 + `definition_sha256` 校验（`E_REGISTRY_HASH_MISMATCH`）、规范相对路径防穿越（`E_REGISTRY_PATH_TRAVERSAL`）、`scope_prefixes` 命名空间隔离防依赖混淆（`E_REGISTRY_SCOPE_VIOLATION`）、以及通过 `auth_secret` 绑定 `ctx.secret(...)` 零凭据泄漏；
- **核心 REST 端点**：`GET /v1/registry`（发现与 ETag）、`GET /v1/ports`（目录清单 + `If-None-Match` / `304`）、`GET /v1/search?q=...`（模糊搜索融合）、`GET /v1/ports/<id>[?version=<ver>]`（完整文件网络路径与 SHA-256 清单）。

```bash
# 一键启动自包含原生 C++ HTTP 注册表服务（无宿主 Python/Node 依赖）
gcpkg install --ports ./plugins:./sys-ports:./ports plugins/registry/http-server
gcpkg run plugins/registry/http-server -o host=127.0.0.1 -o port=8080 -o root=./my-apps

# 客户端安装 @port-registry:http 插件后，零本地源码树即可搜索、安装并运行应用
gcpkg install --ports ./plugins:./sys-ports:./ports plugins/registry/http
gcpkg --ports http://127.0.0.1:8080/v1 search my-app
gcpkg --ports http://127.0.0.1:8080/v1 install my-app
gcpkg run my-app
```

---

## 6. 活跃核心工具与基础 Port 索引

| 端口 | 版本 | 家族规模 | 说明 |
| --- | --- | :---: | --- |
| `ports/llvm-project` | `23.1.7` | 141 端口 | Clang / LLD / LLVM / MLIR / libc++ / compiler-rt，含官方声明式 `apt-llvm`（`https://apt.llvm.org/`） |
| `ports/7zip--ip7zip` | `26.06` | 83 端口 | 7-Zip 全功能点原子化家族（0 vendored `Blake2s`/`Xxh64`） |
| `ports/gcc--gnu` | `16.2.0` | 58 端口 | GNU 编译器套件与 `libstdc++`/`libgcc`/`libgomp` 功能点家族 |
| `ports/winsdk--microsoft` | `10.0.28000.3231` | 56 端口 | Windows SDK（支持非外部 `binary` NuGet Store + `winget` + `choco` + `external`） |
| `ports/zig--ziglang` | `0.17.1` | 52 端口 | Zig 编译器与交叉标准库/运行库功能点家族 |
| `ports/tar--gnu` | `1.35` | 51 端口 | GNU Tar 与 `gnulib` 归档功能点家族 |
| `ports/msvc--microsoft` | `19.44.35230` | 49 端口 | MSVC 工具链与 STL/VCRuntime（支持非外部 `binary` Store + `winget` + `choco` + `external`） |
| `ports/curl` | `8.13.0` | 48 端口 | **权威功能点原子化标杆**（`rand`/`parsedate`/`cookie`/`vtls`/`libcurl`/`cli`） |
| `ports/pkgconf` | `2.4.3` | 20 端口 | 轻量纯 C `pkg-config` 替代实现（无 CMake 自举底座） |
| `sys-ports/*-cli` | — | 10 端口 | 10 个 OS 包管理器 CLI 薄封装（`apt`/`dnf`/`pacman`/`apk`/`zypper`/`pkg`/`brew`/`winget`/`scoop`/`choco`） |

> 查看当前仓库完整实时清单请运行：`gcpkg ports --ports ./plugins:./sys-ports:./ports`；对任一家族执行零副作用全分支验证请运行：`gcpkg install --formal-test --all-modes --require-formal-hook --fault-matrix --ports ./plugins:./sys-ports:./ports <port>`。
