# 工具链、原子化 LLVM 与交叉编译（Toolchain）

`gcpkg` 将**编译器软件本体**与**工具链驱动适配器**彻底解耦，并采用 **Clang + LLD 优先** 的跨平台工具链策略（Linux、macOS、FreeBSD、Android 与原生 Windows 全平台一致）。

```bash
# 安装 C/C++ 工具链协调插件，解锁 toolchain / triplet / compdb / doctor 命令
gcpkg install --ports ./plugins:./sys-ports:./ports plugins/toolchain/c-toolchain
gcpkg toolchain
gcpkg doctor
```

---

## 1. 软件本体与驱动插件的分层结构

| 角色 | 目录 | 代表端口 | 职责 |
| --- | --- | --- | --- |
| **编译器软件本体** | `ports/` | `ports/llvm-project`（默认 `23.1.7`）、`ports/gcc--gnu`、`ports/zig--ziglang`、`ports/msvc--microsoft`、`ports/winsdk--microsoft`、`ports/cuda-toolkit--nvidia` | 提供真实编译器、链接器与二进制工具（支持 `mode=external`/`binary`/`apt`/`source`） |
| **编译器驱动插件** | `plugins/toolchain/drivers/` | `clang`、`gcc`、`msvc`、`zig` | 单向依赖对应软件端口，通过 `ctx.dep(...)` 获取精确可执行路径与链接器标志，对外提供 `@c-driver` 能力 |
| **工具链协调器** | `plugins/toolchain/c-toolchain` | `c-toolchain`（及 `[bootstrap]`） | 组合 `@profile` + `@c-driver` + `compdb` + `pkgconfig`，注入统一构建环境并执行 Gate 1/2 冲突门禁 |
| **编译数据库拦截器** | `plugins/toolchain/compdb` | `compdb` | 采集、合并与归一化跨依赖 `compile_commands.json` 与 `.clangd`，严格隔离 Target/Host 拦截器 |
| **Store `.pc` 封装** | `plugins/toolchain/pkgconfig` | `pkgconfig` | 显式依赖 `ports/pkgconf`，专责 Store 内部 `.pc` 生成与 `PKG_CONFIG_PATH` 隔离（wrapper 写入构建私有目录） |

---

## 2. 默认策略与配置优先级

### 默认策略

- **Clang + LLD 优先**：默认 `@c-driver` 为 `plugins/toolchain/drivers/clang`，优先使用与 Clang 同目录的 `ld.lld`（生成 `-fuse-ld=lld`），且只向链接阶段下发链接器标志（不传入 `-c` 编译阶段）。
- **保持多调用符号链接名**：通过 `plugins/channels/external` 绑定宿主机 LLVM 时，保留 `clang++`、`ld.lld`、`llvm-ranlib` 等多调用符号链接的原始叶名（不破坏 `argv[0]` 驱动模式识别）。
- **拒绝隐式降级**：找不到 Clang 时直接报错并提示安装或配置方式，不静默回退到宿主机 `cc`/`gcc`/`cl.exe`。
- **支持多驱动共存与切换**：可通过 `--provider @c-driver=plugins/toolchain/drivers/gcc` 或 `zig` 切换编译器；针对极少数必须使用 GCC 的上游库，在端口 `features.yaml` 中声明 `compiler_policy: gcc-only` 与节点级 `provider_overrides: { "@c-driver": "plugins/toolchain/drivers/gcc" }`，并默认构建 `.so` 共享库，与 Clang 端口安全并发共存（详见 [ABI_AND_MIGRATION.md](ABI_AND_MIGRATION.md)）。

### 工具链选择优先级（由高到低）

1. 命令行参数：`--provider @c-driver=...`、`--target=...`
2. 项目配置：`<project>/gcpkg.yaml` / `workspace.yaml` 中的 `providers:` 与 `options:`
3. Store / 用户配置：`config.yaml` 中的 `providers:` 与 `profiles:`
4. 环境变量：`GCPKG_LLVM_HOME` / `LLVM_HOME` / `LLVM_ROOT`（供 `ports/llvm-project[mode=external]` 优先探测）
5. `ports/llvm-project` 默认候选目录（按版本从高到低依次查找 `/usr/lib/llvm-23`、`/usr/lib/llvm-22`、`/usr/lib/llvm-21`、`/usr/lib/llvm-20`、`/opt/homebrew/opt/llvm`、`C:/Program Files/LLVM`）

---

## 3. `ports/llvm-project`（默认版本 `23.1.7`，131 个原子端口）

### 快速获取 Clang/LLD 工具链（Stage-0）

```bash
PORTS="./plugins:./sys-ports:./ports"

# 方式 1：只读绑定本机已安装的 LLVM（默认 mode=external，零修改宿主机）
export GCPKG_LLVM_HOME=/usr/lib/llvm-23
gcpkg install --ports "$PORTS" ports/llvm-project

# 方式 2：零 root 直接下载官方 Linux-X64 预编译包（带官方 SHA-256 校验）
gcpkg install --ports "$PORTS" --mode=binary ports/llvm-project

# 方式 3：通过 OS 包管理器安装（需显式授权修改宿主机）
gcpkg install --ports "$PORTS" --mode=apt --allow-host-install ports/llvm-project
```

### 按需原子源码构建任意 LLVM/Clang/LLD 组件（Stage-2）

`ports/llvm-project/` 按上游 monorepo 目录拆分为完整原子树，任意子包均不执行上游根级巨型 `CMakeLists.txt`：

- **L0 配置头端口（零 C++ 编译）**：`ports/llvm-project/llvm/config` 与 `ports/llvm-project/clang/config`，基于分层 `platform_macros.yaml` 生成 `llvm/Config/{config.h,llvm-config.h,abi-breaking.h,Targets.def,...}` 与 `clang/Config/config.h`；
- **基础库与 TableGen**：`llvm/demangle` → `llvm/support`（链接 `ports/zlib--madler` + `ports/zstd--facebook` 与便携 BLAKE3）→ `llvm/targetparser` / `llvm/tablegen` → `llvm/tools/llvm-tblgen`（运行于 `@host`）；
- **核心与前端组件**：`llvm/ir`、`clang/tools/clang-tblgen`（`@host`）、`clang/basic`、`clang/lex`、`lld/cli`、`mlir/*`、`compiler-rt/*`、`libcxx` 等，均仅定向解压本组件目录并按单组件轻量 CMake 独立构建，输出纯相对 `*Config.cmake`、`${pcfiledir}/../..` `.pc` 与 `$ORIGIN` RPATH。

```bash
# 仅构建所需的最小 LLVM 组件（无需编译整套 LLVM）
gcpkg install --ports "$PORTS" ports/llvm-project/llvm/demangle
gcpkg install --ports "$PORTS" ports/llvm-project/llvm/support
gcpkg install --ports "$PORTS" ports/llvm-project/llvm/ir
```

---

## 4. 正交目标画像与交叉编译

使用 `--target` 指定由 `plugins/{os,arch,runtime,hw}` 因子插件动态组合的目标画像（或在 `config.yaml` 中使用自定义 `profiles:` 别名）：

```bash
PORTS="./plugins:./sys-ports:./ports"

# 在 x86_64 Linux 宿主机交叉构建 aarch64 glibc 目标库
gcpkg install --ports "$PORTS" \
  --target="os=linux,arch=aarch64,libc=glibc,stdlib=libstdc++" \
  ports/zlib--madler

# 交叉构建 FreeBSD PowerPC64LE + libc++ 目标库
gcpkg install --ports "$PORTS" \
  --target="os=freebsd,arch=ppc64le,libc=freebsd-libc,stdlib=libc++" \
  ports/zlib--madler

# 交叉构建 Android API 29 ARM64 + Bionic + libc++
gcpkg install --ports "$PORTS" \
  --target="os=android,arch=aarch64,libc=bionic,stdlib=libc++,api=29" \
  ports/zlib--madler

# 使用 Zig 驱动指定低版本 glibc 下限（在现代宿主机产出兼容旧 glibc 2.28 的二进制）
gcpkg install --ports "$PORTS" \
  --provider @c-driver=plugins/toolchain/drivers/zig \
  --target="os=linux,arch=x86_64,libc=glibc,stdlib=libstdc++" \
  ports/zlib--madler
```

交叉编译时的关键行为：
1. **构建期/运行期自动分轨**：四元组 DAG 自动将 `build_dependencies`（编译器、CMake、Ninja、`llvm-tblgen`/`clang-tblgen`、`protoc`、编译期 `.so` 插件）绑定到构建宿主 `host_profile`，将 `runtime_dependencies` 绑定到 `target_profile`；
2. **零目标二进制执行验证**：`plugins/profiles/compose` 通过向交叉编译器执行单次 `-dM -E` 预处理，由各因子插件静态核验目标宏（如区分 `__ANDROID__` 与 `__linux__`、`__FreeBSD__`、`__powerpc64__` 端序），绝不在宿主机运行目标架构二进制；
3. **Zig 隔离 shim**：`plugins/toolchain/drivers/zig` 生成的封装脚本严格位于当次构建私有目录 `ctx.build_dir/.gcpkg-shims/`，多并发构建零竞态；
4. **原生 Win32 支持**：Windows 与 POSIX 共享同一套 `Source/Core/Process.cpp` 与 `plugins/os/windows` / `plugins/binfmt/pe` 实现。
