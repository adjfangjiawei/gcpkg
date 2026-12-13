# Port 目录与 `schema: 2` 规范（Ports）

`gcpkg` 仓库提供 **1,600+ 个端口**，分布在三个职责正交的根目录中：
- **`plugins/`**：纯能力插件（二进制格式解析、OS/架构/运行时/硬件因子、获取与压缩、VCS、工具链驱动、构建系统、渠道、Store 协议、重定位、迁移、沙箱、工作区等）；
- **`sys-ports/`**：OS、内核与硬件驱动边界系统库（`glibc`、`nvidia-driver`、`util-linux`、`ncurses--gnu`、`wayland--freedesktop`、`libnl--thom311`、`elfutils--sourceware`、OS 包管理器 CLI 薄封装等）；
- **`ports/`**：全部上游软件本体（编译器、构建工具、网络 CLI、数据端口与基础/应用库）。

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
gcpkg search zlb --ports "$PORTS"
gcpkg search "ffmpeg avc" --ports "$PORTS"
gcpkg search ltbl --limit 5 --ports "$PORTS"
gcpkg search @store:ssh --root plugins --ports "$PORTS"
gcpkg search --installed zlib --json

# 列出全部已发现端口（可带模糊过滤词与 --root plugins|sys-ports|ports）
gcpkg ports --ports "$PORTS"
gcpkg ports llvm --root ports --ports "$PORTS"

# 全仓静态校验（schema、行为 Lua、依赖可达性、无环、原子化门禁）
gcpkg check --ports "$PORTS"

# 查看端口详细信息、安装模式、特性开关与版本范围（拼写错误自动给出 Top-5 "Did you mean" 建议）
gcpkg info ports/ffmpeg/avcodec --ports "$PORTS"
gcpkg features ports/curl --ports "$PORTS"
gcpkg versions ports/zlib--madler --ports "$PORTS"

# 静态展开四元组依赖图（零脚本执行）
gcpkg graph ports/openssl/ssl --ports "$PORTS"
gcpkg graph 'ports/ffmpeg/avcodec[shared,x264]' --ports "$PORTS"

# 安装指定版本、模式或特性组合
gcpkg install --ports "$PORTS" ports/zlib--madler@1.3.1
gcpkg install --ports "$PORTS" 'ports/ffmpeg/avcodec[shared,cuvid]' -j 8
gcpkg install --ports "$PORTS" --mode=apt --allow-host-install ports/zlib--madler

# 洁净卸载（完整清理 pkg/src/build/compdb/logs/manifest/pins/locks；默认受反向依赖与活跃租约保护）
gcpkg uninstall --dry-run ports/zlib--madler
gcpkg uninstall ports/zlib--madler --cascade --autoremove
gcpkg uninstall ports/zlib--madler --all --keep-src --keep-logs

# OS 渠道包安全连带卸载宿主包（经五重安全门禁保护，绝不误删宿主机原有包或共享包）
gcpkg uninstall --purge-host --dry-run ports/zlib--madler
gcpkg uninstall --purge-host ports/zlib--madler

# 带租约保护的全目录垃圾回收（含清理过期死 PID 租约与远程注册表物化缓存）
gcpkg gc --dry-run
gcpkg gc --prune --clean-build --cache --registry-cache
```

---

## 2. 统一 `schema: 2` 文件契约

每个端口目录必须同时包含**静态声明数据**与**主动行为 Lua**：

| 文件 | 适用范围 | 职责 |
| --- | --- | --- |
| `features.yaml` | 所有端口（必填） | 唯一静态元数据真源：版本、模式（`modes:`）、依赖（`build_dependencies` / `runtime_dependencies`）、特性（`features:`）、条件谓词（`when:` / `host_when:`）、提供能力（`provides:`）、最小权限（`permissions:`） |
| `build.lua` | 所有端口（必填） | 定义如何根据选定 `mode` 与 `features` 获取、构建、投影并安装到 `ctx.prefix` |
| `use.lua` | 库 / 工具 / 数据 / 系统边界端口 | 主动定义 `activate(ctx, env, manifest)`：说明本端口如何被下游消费（注入运行时环境、暴露工具路径、生成实例配置文件等） |
| `plugin.lua` | `plugins/*` 能力插件 | 实现 `init(scope, manifest)`，暴露 `api`、`services`、`hooks`、`commands`、`abi_axes` |
| `run.lua` | `executable: true` 可执行端口 | 实现 `run(ctx)`，安装时不可变落盘至 Store 供 `gcpkg run` 自包含执行 |
| `facts.yaml` / `platform_macros.yaml` | 可选静态数据表 | 外置大型静态平台宏、架构表、TableGen 规则等，避免硬编码在 Lua 脚本中 |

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
| `modes.<m>.build_dependencies` | 仅在构建宿主（`host_profile`）生效的构建工具、构建系统、代码生成器与编译期插件 |
| `modes.<m>.runtime_dependencies` | 随目标产物进入目标环境（`target_profile`）与远程部署闭包的运行期依赖 |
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

## 4. 原子化大型生态家族

大型多模块仓库按最小可复用目标拆分为独立原子子包，每个子包仅定向解压所需路径（`extract_paths`）、不运行上游顶层巨型配置脚本、不在安装后删除同族邻居产物，并统一产出 `VERSION`/`SOVERSION`、纯相对 `$ORIGIN`（Linux/FreeBSD/Android）或 `@loader_path`（macOS）RPATH、带全局防重入守卫的纯相对 `*Config.cmake`（含 `IMPORTED_SONAME`）与 `${pcfiledir}/../..` 可重定位 `.pc` 文件：

- **`ports/llvm-project/`（23.1.7，131 个目录）**：
  - 根伞包默认 `mode=external`（快速绑定宿主机 Clang/LLD），同时提供 `binary`、`apt` 与完整 `source` 原子树；
  - `llvm/config` 与 `clang/config` 为零 C++ 编译 L0 配置头端口；
  - `llvm/demangle` → `llvm/support`（链接 `zlib--madler` + `zstd--facebook`）→ `llvm/targetparser` / `llvm/tablegen` → `llvm/tools/llvm-tblgen`（`@host`）→ `llvm/ir`、`clang/*`、`lld/*`、`mlir/*` 等逐组件独立构建。
- **`ports/ffmpeg/`（7 个原子子库 + 零重编伞包）**：
  - `ffmpeg/avutil`、`ffmpeg/swresample`、`ffmpeg/swscale`、`ffmpeg/avcodec`（支持 `[cuvid]` NVDEC 与 `[x264]`）、`ffmpeg/avformat`、`ffmpeg/avfilter`、`ffmpeg/avdevice`；
  - 使用 `platform_macros.yaml` + 纯 Lua 3 态依赖求解 + 单组件 `atomic.mk`，直接编译目标子库，支持 `[static]` / `[shared]` 与多 OS 渠道。
- **`ports/abseil/`（24 个端口）**：`abseil/headers` + 22 个无环原子模块 + 零重编 `abslConfig.cmake` 伞包。
- **`ports/openssl/`**：L0 `openssl/config` → `openssl/crypto` → `openssl/ssl` → `openssl/cli`，根目录为纯 `meta` 伞包。
- **`ports/glib--gnome/`**：`core` → `gmodule` → `gobject` → `gio` 逐库独立轻量构建。
- **`ports/protobuf--protocolbuffers/`、`ports/boringssl--google/`、`ports/libevent/`、`ports/libwebp--webmproject/`、`ports/texlive--tug/`、`ports/pkgconf/`**：均按原子化规范拆分，其中 `ports/pkgconf/libpkgconf` 与 `ports/pkgconf/cli` 使用 `plugins/systems/cc` 直接编译，无需 CMake/Autotools/Make。
- **`sys-ports/` 系统级原子化家族**：`sys-ports/util-linux/*`（`libuuid`/`libblkid`/`libmount`/`libfdisk`/`libsmartcols`）、`sys-ports/wayland--freedesktop/*`（`scanner`/`client`/`server`/`cursor`/`protocols`）、`sys-ports/ncurses--gnu/*`（`config`/`tinfo`/`core`/`panel`/`menu`/`form`）、`sys-ports/libnl--thom311/*`（`core`/`genl`/`route`）、`sys-ports/elfutils--sourceware/*`（`libelf`/`libdw`）、`sys-ports/numactl/libnuma`、`sys-ports/libattr--savannah`、`sys-ports/libseccomp--seccomp`。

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

- **两阶段按需物化**：`search` / `info` / `features` / `graph` 仅读取轻量目录并按需懒拉候选节点的 `features.yaml`（零 `build.lua` 下载）；仅在 `install` 选中目标节点后才拉取 `files[]` 与祖先 `family_files[]`（如 `../_common.lua`）至 `<store>/cache/registry/` 规范目录树并严格执行 `E_PORT_MISSING_BEHAVIOR_LUA` 与 SHA-256 校验；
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

## 6. 常用库精选

| 端口 | 版本 | 形态 | 说明 |
| --- | --- | --- | --- |
| `ports/asio` | asio-1-34-2 | 头文件库 | Standalone Asio 异步 I/O C++ 库 |
| `ports/glm` | 1.0.1 | 头文件库 | OpenGL Mathematics C++ 数学库 |
| `ports/nlohmann-json` | 3.11.3 | 头文件库 | 现代 C++ JSON 库 |
| `ports/utfcpp` | v4.0.6 | 头文件库 | 轻量 UTF-8 C++ 头文件库 |
| `ports/parallel-hashmap` | v1.4.1 | 头文件库 | 高性能并发哈希表与 B-Tree |
| `ports/zlib--madler` | 1.3.1 | C 库 | 标准 zlib 压缩库 |
| `ports/zstd--facebook` | 1.5.7 | C 库 | Zstandard 高速压缩库 |
| `ports/fmt--fmtlib` | 11.2.0 | C++ 库 | 现代 C++ 格式化库 |
| `ports/spdlog--gabime` | 1.15.3 | C++ 库 | 快速 C++ 日志库 |
| `ports/curl` | 8.13.0 | C 库/CLI | 多协议 URL 传输库与命令行工具 |
| `ports/openssl` | 3.4.1 | C 库/CLI | TLS/SSL 与密码学原子化套件 |
| `ports/sqlite3` | 3.46.1 | C 库 | 嵌入式关系型数据库 |
| `ports/civetweb` | v1.16 | C/C++ 库 | 可嵌入 HTTP/WebSocket 服务器 |
| `ports/nng` | v1.8.0 | C 库 | 轻量消息与通信协议库 |
| `ports/meshoptimizer` | v0.22 | C++ 库 | 3D 网格优化与压缩库 |
| `ports/ftxui` | v5.0.0 | C++ 库 | 函数式终端 UI 库 |
| `ports/bzip3` | 1.4.0 | C 库 | 高压缩率 bzip3 压缩库 |

<details>
<summary>展开经典生态分层快照（完整 1,600+ 实时列表请运行 <code>gcpkg ports --ports ./plugins:./sys-ports:./ports</code>）</summary>

- **基础无依赖库（L0）**：`ports/abseil/headers`、`ports/asio`、`ports/blake3`、`ports/brotli`、`ports/bzip2--sourceware/libbz2`、`ports/cares`、`ports/catch2`、`ports/cjson`、`ports/cli11`、`ports/double-conversion`、`ports/eigen`、`ports/expat`、`ports/fftw`、`ports/flatbuffers`、`ports/fmt--fmtlib`、`ports/gflags`、`ports/glm`、`ports/gmp`、`ports/highway`、`ports/jemalloc`、`ports/libjpeg-turbo`、`ports/libogg`、`ports/libsodium`、`ports/libuv`、`ports/lua`、`ports/lz4`、`ports/mbedtls--armmbed`、`ports/mimalloc`、`ports/nlohmann-json`、`ports/opus`、`ports/pcre2`、`ports/pugixml`、`ports/rapidjson`、`ports/simdjson`、`ports/simdutf`、`ports/snappy`、`ports/sqlite3`、`ports/stb`、`ports/tinyxml2`、`ports/tomlplusplus--marzer`、`ports/utf8proc`、`ports/xxhash--cyan4973`、`ports/xz`、`ports/yaml-cpp--jbeder`、`ports/yyjson`、`ports/zlib--madler`、`ports/zlib-ng`、`ports/zstd--facebook`。
- **中层核心库（L1–L2）**：`ports/curl`、`ports/freetype`、`ports/glib--gnome/*`、`ports/glog`、`ports/gnutls`、`ports/libarchive`、`ports/libevent/*`、`ports/libgit2`、`ports/libpng`、`ports/libssh2`、`ports/libtiff`、`ports/libvorbis--xiph`、`ports/libvpx`、`ports/libwebp--webmproject/*`、`ports/libwebsockets--warmcat`、`ports/libxml2--gnome`、`ports/nghttp2`、`ports/openssl/*`、`ports/protobuf--protocolbuffers/*`、`ports/re2`、`ports/spdlog--gabime`。
- **上层多媒体与图形栈（L3–L5）**：`ports/ffmpeg/*`、`ports/fontconfig`、`ports/harfbuzz`、`ports/libass`、`ports/openal`、`ports/opencv/*`、`ports/qt/*`、`ports/sdl3`。
- **系统边界库（`sys-ports/`）**：`sys-ports/alsa-lib--alsa-project`、`sys-ports/dbus--freedesktop`、`sys-ports/elfutils--sourceware/*`、`sys-ports/glibc`、`sys-ports/libattr--savannah`、`sys-ports/libdrm--freedesktop`、`sys-ports/libffi`、`sys-ports/libnl--thom311/*`、`sys-ports/libseccomp--seccomp`、`sys-ports/liburing--axboe`、`sys-ports/ncurses--gnu/*`、`sys-ports/numactl/libnuma`、`sys-ports/nvidia-driver`、`sys-ports/systemd`、`sys-ports/util-linux/*`、`sys-ports/wayland--freedesktop/*`。

</details>
