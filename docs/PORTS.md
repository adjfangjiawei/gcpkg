# Port 目录与 `schema: 2` 规范（Ports）

`gcpkg` 当前纯净活跃仓库的规范 `schema: 2` 端口分布在三个职责正交的根目录中（随时以 `gcpkg ports --ports ./plugins:./sys-ports:./ports` 查询实时清单）：
- **`plugins/`**：纯能力插件（二进制格式解析、OS/架构/运行时/硬件因子、获取与压缩、VCS、工具链驱动与编译拦截器、构建系统、策略校验 `policy/atomic`、渠道、Store 协议、远程注册表、重定位、迁移、沙箱、工作区等）；
- **`sys-ports/`**：OS、内核与硬件驱动边界系统库及各平台包管理器 CLI 薄封装（`apt-cli`/`dnf-cli`/`pacman-cli`/`apk-cli`/`zypper-cli`/`pkg-cli`/`brew-cli`/`winget-cli`/`scoop-cli`/`choco-cli`/`codesign-cli`/`conan-cli`/`macports-cli`/`nix-cli`/`pkg-config-cli`/`vcpkg-cli` 等）；
- **`ports/`**：上游软件本体与可重定位数据 Port，**全部必须严格遵守 [ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md) 写死的“不可再分单功能点原子化尺度”与“第三方库唯一归属、绝不乱放”铁律**。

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

# 按软件功能/关键词/标签查询全仓原子真实软件示例（读取 features.yaml 的 examples: 声明）
gcpkg examples "URL 防火墙" --ports "$PORTS"
gcpkg examples --tag parser --ports "$PORTS"
gcpkg examples --port ports/curl --ports "$PORTS"
gcpkg examples --missing --root ports --ports "$PORTS"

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
| `features.yaml` | 所有端口（必填） | 唯一静态元数据真源：版本、`outputs:`、模式（`modes:`）、三类正交依赖（`build_dependencies` / `consume_dependencies` / `runtime_dependencies`）、延迟宿主契约（`runtime_contracts:`）、特性（`features:`）、条件谓词（`when:` / `host_when:`）、提供能力（`provides:`）、最小权限（`permissions:`）、真实软件示例功能说明（`examples:` 或 `no_example_reason:`） |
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

## 4. 功能点原子化尺度与第三方库唯一归属铁律（强制规范见 [ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md)）

> [!IMPORTANT]
> **全仓唯一原子化尺度（写死规范，详见 [ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md)）**：
> 1. **代码行级功能归属公理（严禁按模块、严禁按文件名！）**：具体原子化的标准**必须以每一行库的具体代码实现的功能为准**，绝对不能以“上游模块/目录”为单位，也绝对不能以“文件名称”作为标准！既不能把多个独立功能糊成粗桶（如 `zstd` 把 `hist`/`fse-compress`/`fse-decompress`/`huf-compress` 糊成 `entropy`，或把 `huf-decompress`/`ddict`/`decompress-block`/`decompress-frame` 糊成 `decompress`，或 `bzip2` 把 `blocksort`+`huffman` 糊成 `huffman`），也不能看到单个大文件（如 `xxhash.c`、`patchelf.cc`、`zstd_compress.c`、`bzlib.c`）内含多个独立功能就因“它是同一个文件”而不做源码级 Patch 拆解！
> 2. **第三方库严格单一归属、绝不乱放**：
>    - 不属于本 Port 的第三方库（如 `xxhash`、`libb2`、`libdivsufsort`、`zlib`、`zstd`、`openssl`、`grpc`、`cpp-httplib`）**只能放在其唯一归属的顶级 `ports/<pkg>--<owner>`**，严禁在消费方 Port 内编译 vendored 副本或设立越权包装子包；
>    - 第三方依赖边**只能挂在代码行中真正 `#include`/调用它的精确功能原子上**（例如 `zstd/hist` 绝不能乱挂 `xxhash`，`curl/vtls-openssl` 与 `curl/vtls-mbedtls` 各自独立挂载各自 TLS 依赖，L0 `config`/`headers` 零可选第三方依赖）。
> 3. **100% 真实源码覆盖守恒 + 真机 `gcpkg install` 编译链接实证**：禁止抽样丢弃源码、禁止拷贝未渲染 `.h.in`、禁止无 `when:` 混编多架构汇编；所有 `.lua` 零静态值硬编码；所有薄组装库统一产出 `VERSION`/`SOVERSION`、纯相对 `$ORIGIN`/`@loader_path` RPATH、带防重入守卫的纯相对 `*Config.cmake`（含 `IMPORTED_SONAME`）与 `${pcfiledir}/../..` `.pc` 文件，且必须经真机 `gcpkg install` 实编 + 真实 API/CLI 断言通过方可视为达标。

### 当前活跃 `ports/` 家族原子化整改状态（实事求是追踪）

| 活跃家族 | 当前版本 | 当前状态 | 说明或整改方向（严格对齐 [ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md)） |
| --- | --- | --- | --- |
| **`ports/pkgconf/`** | `2.3.0` | **已拆分，Linux 实编验收** | 22 个原子 + `lib`/`cli`/`bomtool`；与上游未拆分构建对比 680 条查询，输出一致 |
| **`ports/xxhash--cyan4973/`** | `0.8.4` | **已拆分，Linux 实编验收** | `xxh32`/`xxh64`/`xxh3`/`x86dispatch` 由单文件 Patch 拆出 + `libxxhash`/`cli` |
| **`ports/libb2--blake2/`** | `0.98.1` | **已拆分，Linux 实编验收** | `blake2s`/`blake2b`/`blake2sp`/`blake2bp` + `libb2`；只编译上游的参考实现，不含 SIMD 版本 |
| **`ports/libdivsufsort--y-256/`** | `2.0.1` | **已拆分，Linux 实编验收** | 新增家族：10 个原子 + `libdivsufsort`（10 个导出符号与上游一致）；`zstd` 的字典训练改用本端口，不再编译 vendored 副本 |
| **`ports/zstd--facebook/`** | `1.5.7` | **已拆分，Linux 实编验收** | 88 个原子 + `libzstd`（187 个导出符号与上游 Makefile 构建一致）+ `cli`；`XXH64` 与 `divsufsort` 来自各自端口；可选特性 `legacy`/`deprecated`/`gzip` |
| **`ports/zlib--madler/`** | `1.3.1` | **已拆分，Linux 实编验收** | 15 个原子 + `libz`（88 个导出符号及符号版本与上游一致） |
| **`ports/bzip2--sourceware/`** | `1.0.8` | **已拆分，Linux 实编验收** | 14 个原子 + `libbz2`（35 个导出符号与上游一致）+ `cli`/`bzip2recover` |
| **`ports/attr--savannah/`** | `2.5.2` | **已拆分，Linux 实编验收** | 16 个原子 + `libattr`（26 个导出符号及符号版本与上游一致）+ `attr`/`getfattr`/`setfattr` |
| **`ports/libxml2--gnome/`** | `2.14.5` | **已拆分，Linux 实编验收** | 83 个原子 + `libxml2`（1390 个导出符号与上游一致）+ `xmllint`/`xmlcatalog`；zlib、lzma、HTTP、ICU 未启用，`iconv` 仅 Linux 启用 |
| **`ports/ninja--ninja-build/`** | `1.12.1` | **已拆分，Linux 实编验收** | 42 个原子（其中 4 个仅 Windows）+ `cli` |
| **`ports/patchelf--nixos/`** | `0.18.0` | **已拆分，Linux 实编验收** | 12 个原子（`src/patchelf.cc` 按功能 Patch 拆解，可作为 C++ 库使用）+ `cli`；24 项编辑结果与上游逐字节一致 |
| **`ports/7zip--ip7zip/`** | `26.06` | **已拆分，Linux 实编验收** | 374 个原子（8 个仅 Windows，6 个仅 POSIX）+ `lib7z`（接口同上游 `7z.so`，不支持外部编解码器文件）+ `cli`；每种格式、编解码器与哈希各为一个原子；`BLAKE2sp`/`XXH64` 来自 `libb2`/`xxhash`；与上游未拆分构建对比 761 个样本、96 项写入任务，结果一致；全部原子另经 Windows/macOS 交叉编译（未运行） |
| **`ports/curl/`** | `8.13.0` | **相对较好但仍未完全合格（待深化整改）** | 拆散 `containers`/`proto-http`/`proto-rtsp`/`cfilters`/`vauth-basic`/`proxy`/`vdns`/`vtls`（各 TLS 后端独立原子）/`cli`，并将 `_common.lua` 静态表外置 `atoms.yaml` |
| **`ports/tar--gnu/`** | `1.35` | **已拆分，Linux 实编验收** | 287 个原子（gnulib 按代码行功能点拆解，`config`/`headers`/`settings` 为 L0；63 个仅 musl/BSD/macOS 构建、3 个需 `acl`/`selinux` 存根端口）+ `cli`/`rmt`；`xattrs` 默认开，`acl`/`selinux`/`iconv`/`nls`/`rmt` 按特性选配；glibc Linux 真机实编 223 个叶子原子 + 伞包、220 个 `[shared]`、220 个 `pkg-config --static` 独立链接、`nm` 0 重复符号 0 依赖环、`--formal-test` 63 项全过；与上游未拆分构建对比 23 项功能矩阵（8 种格式、增量快照、diff/update/delete、checkpoint、xattrs 等）逐字节一致 |
| **`ports/fmt--fmtlib/`** | `12.1.0` | **已拆分，Linux 实编验收** | 3 个原子（`headers`/`format`/`os`；`fmt.cc` 仅为 C++20 模块壳不单列）+ `fmt-format`/`fmt-os`；`-fvisibility=hidden`/`-fvisibility-inlines-hidden` + `FMT_API` 对齐上游，64 个导出符号与上游 `libfmt.so` 一致 |
| **`ports/cli11--cliutils/`** | `2.6.2` | **已拆分，Linux 实编验收** | 16 个纯头功能原子（`app`/`option`/`validators`/`extra-validators`/`formatter`/`config-file`/`type-tools`/`encoding`/...）+ 伞包（`CLI/CLI.hpp`）；`impl/*.hpp` 跨原子相对 include 经 Patch 归一为 `<CLI/...>`；每原子按声明闭包最小依赖编译验证，17/17 API 断言套件（每原子 + 伞包）与上游未拆分头树编译运行输出逐字节一致，`--formal-test` 9 项全过 |
| **`ports/nlohmann-json--nlohmann/`** | `3.12.0` | **已拆分，Linux 实编验收** | 33 个功能原子 + 伞包（meta_only 聚合）：`binary-cbor`/`binary-msgpack`/`binary-ubjson`（含 BJData）/`binary-bson` 每格式一原子，`json-patch`/`json-diff`/`json-merge-patch`/`flatten` 每特性一原子，`basic-json`/`parser`/`lexer`/`serializer`/`binary-reader-core`/`binary-writer-core`/`binary-dispatch` 等机器原子。大文件功能切割经 gen 期变体（类外模板定义 `*_inl.hpp` + `__has_include` 钩子）实现"装哪个格式原子就有哪个 API 实现"，无宏开关、零 vendored 第三方（Hedley 为 `JSON_HEDLEY_*` 命名空间化内部共享头，按 zstd 先例归 L0）。已知真实耦合：`sax_parse` 运行时分发在链接层牵连四个格式体（上游架构事实），`binary-dispatch` 原子显式承载该分发体。验证：33 原子+伞包在干净店全装；34/34 API 断言套件（每原子按声明闭包编译+运行，输出与上游未拆分树逐字节一致；负向：未装 cbor 原子时 `from_cbor` 干净链接失败）；`--formal-test` 9 项全过；`nmcheck` 0 atoms/0 symbols（纯头家族无可链接产物，优雅空转）；`pclink` 同上跳过 |
| **`ports/skia--google/`** | `148.0.0` | **已拆分，Linux 实编验收** | 264 个原子（`pathops` 引擎 10 文件凝聚体、`SkOverdrawCanvas` 归属 `canvas-nway`、`opts-{ml3,ml4,pipeline}` 按 `when: arch: x86_64` 分立）+ `config`（生成配置头）+ `libskia`（伞包，含 flattenable 注册生成 TU）。依赖双真源：`atoms.yaml` `atom_deps`=全推导闭包（如实保留 `blend-mode`↔`blitter` 引擎环）、`features.yaml` `consume`=DFS 破反边 DAG（planner 无环；`nmcheck` 按双真源口径 0 重复/0 环/0 越界）。glibc Linux 真机 gcc 实编 220 个启用叶子原子；功能 KAT（MD5/Base64/几何）+ 验收套件 8/8（聚合 static+shared、负向链接、.so 变体等）；与上游未拆分构建（523 个真实源、config 头优先 + 按文件 ISA 旗标）符号对照完全对账：原子并集 5962 强符号 ⊂ unsplit 5978（`only-atoms` 0），差集 16 = glue 专有（`RegisterFlattenablesIfNeeded` + `Sk{Png,Jpeg,Webp}Encoder::Encode` 变体，按声明只编入聚合），聚合 5980 = 另含 2 个生成注册 TU 符号（`PrivateInitializer::InitEffects/InitImageFilters`）；`--formal-test` 9 项全过；`check --policy atomic` 2056 端口 0 错误 |
| **`ports/zig--ziglang/`** | `0.17.1` | **已拆分，Linux 实编验收** | 79 个发行版功能原子（`compiler`/`std-*` 30 域 + 14 个 std 单元原子（`std-c`/`std-object-formats`/`std-containers`/`std-thread`/`std-leb128`/`std-uri`/`std-semver` 等）+ 11 个编译器工具源原子（`compiler-maker`/`compiler-aro`/`compiler-translate-c` 等）+ `docs`/`lldb`/`dist-meta`）。79 组件 extract_paths 与官方 PyPI `ziglang` 0.17.1 发行树（19518 文件）构成**完美双射**（0 未覆盖/0 重叠），逐原子 staging 并集与发行树逐字节一致；KAT 真实编译运行（base64/MD5/json/zon/leb128/uri/semver/containers/thread，wheel lib 与并集 lib 双口径）输出全对；external 契约经 `gcpkg` 真装验证（probe `origin=/usr/local/bin/zig` 0.17.1）；`--formal-test` 矩阵 baseline/`--mode external`/`--mode binary`/`--all-features`/`--json` 全过（`--all-modes` 对含外域渠道家族按引擎语义正确 FAIL：显式模式 `E_FEATURE_UNSAT`=FAIL，仅 feature 展开支记 `SKIPPED_CONSTRAINT`）；`check --policy atomic` 0 错误。修复 `_common.lua` data 组件只拷目录不拷文件的静默缺陷。binary 模式源址 ziglang.org 本宿主不可达，拉源契约经 `sim:fetch_source` 形式化模拟验证 |
| **`ports/libbacktrace--ianlancetaylor/`** | `1.0.0`（commit `0b9b49c` 钉版） | **已原子化+真编验收（§7.0.4 粒度合规）** | **36 功能原子**：13 族基础原子（`state`/`atomic`/`sort`/`simple`/`print`/`fileline`/`posix-io`/`headers` + 互斥变体组 `alloc`（malloc/mmap/instrumented）×3、`view`（read/mmapio）×2、`unwind`（backtrace-core/nounwind）×2、`object-format`（elf-file/macho/pecoff/xcoff/unknown）×5，组与默认成员记于 `platform_macros.yaml` `alternatives:`）+ **`dwarf.c` 按 G1 函数簇拆 8 原子**（`dwarf-buf`/`attr`/`abbrev`/`index`/`lines`/`ranges`/`function`/`lookup`）+ **`elf.c` 拆 9 原子**（`elf-io`/`elf-crc`/`elf-syms`/`elf-debuglink`/`elf-zlib`/`elf-zstd`/`elf-lzma`/`elf-uncompress`/`elf-file`）。§7.0.4 声明式拆分：`patches/{dwarf,elf}.yaml` 锚点规则（簇护栏 `#if defined(LBT_<FILE>_<CLUSTER>)` 对+跨簇导出契约去 static+原型注入，逐规则 find 唯一性断言）由 `tools/verify/gen_libbacktrace_split.py` 生成；跨簇引用闭包含回调式引用（`add_unit_addr`/`unit_addrs_*` 等 26+18 导出符号）。**直证闭环**（`tools/verify/libbacktrace_split_proof.py`，宿主 gcc）：17 簇 TU+10 核心 TU+8 变体 TU 全编译、`--whole-archive` 链接、运行冒烟 `main:17` DWARF file/line + `sym main` ELF symtab 双路解析=功能等价实证（0 个 archive 内部未解析符号）。生成器 `tools/verify/gen_libbacktrace_port.py` 复现+覆盖审计 24 文件 0 未归、共享文件拆分 patch 一致/宏互异 0 违规 |
| **`ports/gcc--gnu/`** | `16.2.0` | **原子化基本完成（平铺根 1,047 文件已拆解）** | **323 个功能组件**（56 子项目 + 94 支撑单元 + 173 编译器本体原子；libbacktrace 已迁出至 `ports/libbacktrace--ianlancetaylor`）：运行时库（`libgo`/`libdruntime`/`libphobos`/`libgrust-*`×4/`libgcobol`/`libgm2-*`×5/`libga68`/`libada`/`gnattools`/`gotools`/`libstdc++-backtrace`/`libsanitizer-backtrace`）、机器描述（`gcc-config-<cpu>`×51 + `gcc-config-<os>`×14（darwin/freebsd/netbsd/openbsd/dragonfly/linux/gnu/solaris/hpux/winnt/lynx/rtems/fuchsia/newlib/vxworks）+ `gcc-config-common`）、支撑单元（`gcc-ginclude`/`gcc-doc`/`gcc-po`/`dist-build-infra`/`dist-meta`）。覆盖审计：平铺根 1,047 文件 **0 未归**、全树展开 24,789 归属 **0 重叠**（生成器 tools/verify/gcc_flat_fix.py 复现）；testsuites/contrib/maintainer-scripts 全树统一记入 `non_atomized`（G4 必需行口径）并入 `exclude_paths`。真机实编：`libgcobol.a/.so`（autotools 全量，quadmath+libxml2 2.14.5 依赖）、`libga68.a` 8 目标 53 导出符号、`libsanitizer_backtrace.a`；`libm2*` 部分（前缀注册体=gm2 引导生成物，文档化边界）。gcpkg source 链 5/5 新原子实装；`--formal-test` baseline/`--all-features`(368 场景)/`--json`/双模式全过；`check --policy atomic` 2178 ports 0 错误。此前已完成：codeload 镜像源址（sha256 `efcf9975…`）、libiberty/libdecnumber/libbacktrace 实编 + demangler KAT、external 契约。**libiberty 粒度合规（§7.0.4）**：65-TU 单原子已拆 **58 功能原子**（G1 逐 TU 公共 API 审读；3 个 G5 捆绑=cp-demangle+cp-demint、pex 三件套、simple-object+4 后端（核心 vtable 互引）；50 条跨原子依赖边=nm oracle 精确核算（编 65 TU→nm --undefined-only→定 TU 归属）；生成器 `tools/verify/gen_libiberty_split.py` 复现+覆盖审计 0 未归 0 多认领 0 无据捆绑）；`libiberty` 组件改 `kind: lib-assembled` 薄组装（引擎 `build_component` 新分支，消费契约 `lib/libiberty.a`+`-liberty` 不变）；直证 `tools/verify/libiberty_split_proof.py`：58 单元真编→ar→薄组装 65 对象→跨单元冒烟运行 OK（cplus_demangle→foo()、pexecute→pex、simple-object 四后端 vtable 解析）|平铺拆解 174 原子（含 gcc-genattr-common——真编实证的边界更正：genattr-common.cc 为独立生成器工具）已过 fm --all-features（23/0）+ policy 2,368 端口 0 错误 + source 级真装抽检。**gen 真编矩阵（tools/verify/gcc_flat_buildcheck.py）**：27/28 生成器工具 + 16/17 KAT 真编实证（唯一 FAIL=genmatch 卡 `builtins.h:23 → <mpc.h>`（GMP/MPFR/MPC 源不可得）；genrecog 运行期段错误=KNOWN-ISSUE）；support 容器 8 OK/5 PARTIAL/11 待续。**DoD 差距（未达"原子化合格"）**：①逐原子真机 `gcpkg install` 实编验收未完（gen 工具=kind data 源载荷，真编证据在 harness 矩阵；kind lib/tool 已接 `plugins/recipe/atomic.lua` 真编管线）；②`examples/` 按用户指示暂缓；③第三方归属裁定见 `platform_macros.yaml`（zlib/intl/libffi 剔除；libiberty/libdecnumber 双仓裁定；**libbacktrace 已迁出**为顶级 Port `ports/libbacktrace--ianlancetaylor`，gcc 顶层拷贝剔除、sanitizer-common 改指顶级 Port；libsanitizer/libstdc++ 内嵌修改版拷贝的行级差异与 §7.0.4 改写=跟进项） |
| **`ports/llvm-project/`** | `23.1.7` | **役一至役六 43 库 155MB 库群 PROOF OK（含 Analysis 最大库+X86 后端）+ 引擎真编升级 + config-spec 完备性实证，全族 141 原子待续验** | 141 库级原子声明式规格（facts.yaml components 段 extract_paths/libs/virtual_files 精确）+ 无 CMake 直编引擎（_common.lua）。**役一直编实证**（`tools/verify/llvm_direct_proof.py`，宿主 g++ 12.2 `-std=c++17`，**无 cmake/ninja/clang**——打破"需配套 clang 构建链"判语）：`llvm/demangle` 6/6 TU→libLLVMDemangle.a（1024 符号）+ 四家 demangle 冒烟 7/7（itanium/rust/dlang/msvc，断言取自 llvm unittests 真例）+ `llvm/support` 172 TU（167 cpp+5 reg*.c）→libLLVMSupport.a（5661 符号）+ APInt/StringRef/SmallVector/path/VersionTuple/raw_ostream 冒烟 10/10——清洁环境重放一次全绿。源码=codeload 镜像 `llvmorg-23.1.7`（sha256 `c1ae5837…`）；生成头=`llvm/Config/{config.h,llvm-config.h,abi-breaking.h}` Linux 真值（上游 *.cmake 模板展开）。**役二扩面**（`llvm_libs_direct_proof.py`，清洁重放一次全绿）：llvm-min-tblgen 自举链→GenVT.inc 生成（鸡生蛋破局）→全量 llvm-tblgen 直编→TargetParser 四件生成头链→六库 .a（TargetParser 17 TU/506 符号、TableGen 14 TU/1247、BinaryFormat 14/264、Option 4/160、TextAPI 15/688、CAS 19/571）+综合冒烟 6/6（Triple 真解析/ELF ≥18 字节真判定/archive magic）——连同役一共**八库 10.5MB 直编库群+双工具**。**役三收口**（facts 修账三则+platform_macros 四则+_common.lua 渲染器四键升级）：生成头 spec 三件齐备（config.h POSIX 全族/string_macros/unquoted_macros、llvm-config.h 六宏、abi-breaking.h 新段）——**spec 完备性决定性验证过：按 spec 渲染的头直编 178/178 全过+三冒烟全绿**（`llvm_config_spec_proof.py` 清洁重放全绿）。**役四扩面**（`llvm_irmc_direct_proof.py` 清洁重放全绿）：IR 83/83→libLLVMCore.a（9.5MB/8713 符号——23 条 tablegen 生成头链前置）+MC 92/92→libLLVMMC.a（3031 符号）+Remarks/Bitstream/LineEditor/Debuginfod——**十五库直编核心枢纽全通**；IR 真功能冒烟 2/2（IR 构造→verify→print——mini 前端管线）。**役五引擎升级**（_common.lua 662→716 行）：stage_libs 占位→真编循环（单库主形 cc.static_lib 真编 .a；多库/无源=BOUNDARY 显式标记不虚构；真库守卫防占位覆盖；glob 补 .c+include 链补 libc/siphash）——`llvm_engine_loop_proof.py` 清洁重放全绿（demangle 6 TU/1024 符号、support 175 TU/5892 符号、bitstream 边界显式、守卫生效）。**役六扩面**（`llvm_stage6_direct_proof.py`）：Analysis 125/125→libLLVMAnalysis.a（11304 符号最大库）+X86 后端 91/91→libLLVMX86CodeGen.a（8893 符号——19 条 target 专属生成头链全通）+DebugInfo 全族 141 TU/Transforms 全族 301/303/Object/Bitcode/Linker/SandboxIR/AsmParser/DWARFLinker/DWP/ProfileData/ObjectYAML——**43 库 155MB 直编库群**+Analysis 真功能冒烟 2/2（TargetLibraryInfo 真查 libc 函数）。**待续**：Target 余族（AArch64/ARM/RISCV…各需 target 生成头链）、CodeGen/SelectionDAG/GlobalISel 深链、clang 系、gate 172 收口 |
| **`ports/msvc--microsoft/`、`winsdk--microsoft/`** | — | **粗粒度/待源码驱动重建** | 须逐一拉取锁定版本上游源码做全量 `#include`/符号分析后按单功能点尺度逐步重建并真机编译验收。当前宿主可达性约束：MS 主机与 GitHub release 资产不可达 |

> “Linux 实编验收”指：在空 Store 中用 gcc（x86_64 Linux）真机安装全部原子、`[static]`/`[shared]` 组装库与 CLI，核对重复符号、依赖环与声明的依赖边，并与上游未拆分构建对比导出符号和 CLI 结果。除 `7zip` 外，这些家族的 Windows 与 macOS 代码尚未编译过。各新原子的 `examples/` 尚未编写。

> 随时运行 `gcpkg ports --ports ./plugins:./sys-ports:./ports` 查看当前仓库实时端口目录。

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

## 6. 实时目录查询与验证命令

- 查看当前仓库全部活跃端口清单：`gcpkg ports --ports ./plugins:./sys-ports:./ports`
- 查阅原子化尺度与第三方归属完整规则：[ATOMIC_GRANULARITY.md](ATOMIC_GRANULARITY.md)
- 执行真机安装编译验收（严守双目录铁律，使用 `gcpkgtest`）：`gcpkg install --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/<suite> --ports ./plugins:./sys-ports:./ports <port>`
- 执行零副作用全分支形式化验证：`gcpkg install --formal-test --all-modes --require-formal-hook --fault-matrix --ports ./plugins:./sys-ports:./ports <port>`
