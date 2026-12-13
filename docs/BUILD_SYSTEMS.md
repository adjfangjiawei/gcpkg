# 构建系统（微内核 + 可插拔工具 port）

`gcpkg` 采用**纯微内核 + 规则插件端口**架构，不替换项目或上游库的构建系统：
- **微内核总线（`lua/gcpkg/bus.lua`）与规则加载器（`core-ports/plugins/recipe-engine/build_rules.lua`）**：内核 `lua/` 中零构建系统实现，也不存在集中式静态注册表；
- **构建系统插件层（`core-ports/systems/<name>/`）**：全部 18 套构建系统（冷启动自举根 `cc`、`make`、`autotools`、`external` 及 `cmake`、`meson`、`gn`、`python`、`cargo`、`go`、`zig`、`npm`、`cabal`、`dune`、`dub`、`fpm`、`asdf`、`auto`）均以自描述端口（`features.yaml` + `plugin.lua`）维护在 `core-ports/systems/` 下，按需动态激活。任何外部 `--ports` 目录或项目 `gcpkg-ports/systems/` 均可零内核改动扩展新构建系统。

| 构建系统 | 实现位置 | port recipe / 内层 system | 原生 compdb |
| --- | --- | --- | --- |
| CMake | `core-ports/systems/cmake/` | `recipe.cmake` / `cmake` | `CMAKE_EXPORT_COMPILE_COMMANDS` |
| Meson | `core-ports/systems/meson/` | `recipe.meson` / `meson` | Meson 原生 `compile_commands.json` |
| GN + Ninja | `core-ports/systems/gn/` | `recipe.gn` / `gn` | `gn gen --export-compile-commands` |
| Python | `core-ports/systems/python/` | `recipe.python` | 拦截层 JSONL |
| Cargo | `core-ports/systems/cargo/` | `recipe.cargo` | 拦截层 JSONL |
| Go | `core-ports/systems/go/` | `recipe.go` | 拦截层 JSONL |
| Zig | `core-ports/systems/zig/` | `recipe.zig` | 拦截层 JSONL |
| npm | `core-ports/systems/npm/` | `recipe.npm` | — |
| C/C++ 直接编译 | `core-ports/systems/cc/`（冷启动根） | `gcpkg.build.cc` | 拦截层 JSONL |
| Autotools | `core-ports/systems/autotools/`（冷启动根） | `recipe.autotools` | 拦截层 JSONL |
| 手写 Makefile | `core-ports/systems/make/`（冷启动根） | `recipe.make` / `makefile` | 拦截层 JSONL |
| 外部 SDK / pkg-config | `core-ports/systems/external/`（冷启动根） | `gcpkg.build.external` / `pkgconfig` | 按实际构建产生 |
| 单文件 / 头文件库 | `core-ports/plugins/recipe-engine/recipe.lua` | `recipe.header` | probe 编译命令 |
| Conan | `core-ports/channels/conan/` + `core-ports/plugins/workspace/inner.lua` | `conan` / `conan_cmd` | 由后续构建系统或拦截层产出 |

## CMake

port 可在 `cmake.defines` 中写上游选项，并通过 `CMAKE_PREFIX_PATH` 自动获得已安装依赖 prefix。项目模式使用 `gcpkg-toolchain.cmake` 与 `gcpkg-cache.cmake`，把 include、libdir、libs 与链接 flags 注入 CMake。用户已有 toolchain 会通过 `GCPKG_CHAINLOAD_TOOLCHAIN_FILE` 保留。交叉编译时另外生成 `<store>/toolchain-<triple>.cmake`，设置 `CMAKE_SYSTEM_NAME/PROCESSOR`、clang 编译器、`*_COMPILER_TARGET` 与 `CMAKE_SYSROOT`，并 chain-load 端口/项目原 toolchain。

CMake 4 移除了对 `cmake_minimum_required(VERSION < 3.5)` 的兼容。引擎检测到 CMake 主版本大于等于 4 时，会统一传入 `-DCMAKE_POLICY_VERSION_MINIMUM=3.5`，并在注入环境、configure / build / install 子进程中设置同名环境变量；用户显式提供的 `-D` 或环境变量优先。adapter 还对重复的 `-DNAME=VALUE` 去重（最后一个生效）：菜谱默认值与特性参数可以写同名选项，最终命令行只出现一次。以上对所有 CMake port 与内层构建生效，不需要为某个上游库打补丁。

## Meson

`gcpkg-meson.ini` 提供编译 / 链接参数与 `cmake_prefix_path`。Meson 原生 compdb、prefix 与 sysconfdir / localstatedir 都按 gcpkg store 布局设置。交叉时生成 `gcpkg-cross.ini` / `<store>/meson-<triple>.ini`，包含 `[binaries]`、`c_args/cpp_args` 与 `[host_machine]`，以 `--cross-file` 下发。

## GN

`recipe.gn` 调用 `gn gen --export-compile-commands`，随后用 `ninja` 构建。`gn`、`ninja` 本身也是源码工具 port。生成的 `.gni` 与 args 文件可向声明 `gcpkg_*` args 的项目提供依赖信息。

## Makefile 与 Autotools

命令行变量覆盖 `CC/CXX/CPPFLAGS/LDFLAGS/LDLIBS/PREFIX`，因此 Makefile 里写死的 `CC=gcc` 也会先被 wrapper 接管，再转发给实际选中的 clang（不是 gcc）。Autotools 使用 `--prefix` 安装到该 port 的 prefix；交叉时自动追加 `--host=<target>` / `--build=<host>`；需要 `autoreconf -fi` 的上游可写 `pre_build`。

## 头文件库

`recipe.header` 直接复制头文件与许可证，并编译一个生成的 probe translation unit。这样每个头文件库也有真实的编译命令，clangd 能解析其 include 路径与宏定义。

## 多系统串联

项目可以声明多个内层系统：

```yaml
systems: [conan, cmake]
```

gcpkg 按声明顺序复用同一份 env 和注入目录。Conan 先生成项目需要的文件，CMake 随后读取这些文件。命令可用 `commands` 或 `--cmd` 覆盖；`@build@`、`@prefix@`、`@toolchain@` 等 token 会展开为当前路径。

## 统一数据库

无论编译命令来自原生 compdb 还是拦截层，最终都会归一化 `file` 路径并合并到项目根或工作区根的 `compile_commands.json`。`gcpkg compdb <project>` 可在不重新编译的情况下重建总库。
