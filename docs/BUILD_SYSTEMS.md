# 构建系统插件（Build Systems）

`gcpkg` 不强迫上游库或用户项目更换构建系统。所有构建系统适配器均作为标准插件端口维护在 `plugins/systems/` 下，遵循严格依赖作用域与离线可复现原则——**仅当端口或项目显式声明依赖对应构建系统插件时才安装并生效**。

---

## 1. 支持的构建系统一览

| 构建系统 | 插件端口 ID | 显式底层工具依赖 | `recipe` 入口 | 编译数据库来源 |
| --- | --- | --- | --- | --- |
| Direct C/C++ | `plugins/systems/cc` | `plugins/toolchain/c-toolchain`（支持 `[bootstrap]`） | `ccSys.compile` / `static_lib` / `shared_lib` / `executable` | 直接记录 + 拦截层 |
| CMake | `plugins/systems/cmake` | `ports/cmake--kitware`、`ports/ninja--ninja-build`、`ports/pkgconf`（`[rules_only]` 仅规则） | `recipe.cmake` | `CMAKE_EXPORT_COMPILE_COMMANDS=ON` |
| Meson | `plugins/systems/meson` | `ports/meson--mesonbuild`（→ `ports/python`）、`ports/ninja--ninja-build`、`ports/pkgconf` | `recipe.meson` | Meson 原生 compdb |
| GN + Ninja | `plugins/systems/gn` | `ports/gn--googlesource`、`ports/ninja--ninja-build` | `recipe.gn` | `gn gen --export-compile-commands` |
| Ninja | `plugins/systems/ninja` | `ports/ninja--ninja-build` | `recipe.ninja` | `ninja -t compdb` |
| GNU Make | `plugins/systems/make` | `ports/gmake--gnu`、`ports/posix-tools` | `recipe.make` | 拦截层 JSONL |
| Autotools | `plugins/systems/autotools` | `[minimal]`：`make` + `posix-tools`；`[gnu]`：+ `m4`/`autoconf`/`automake`/`libtool`/`pkgconf` | `recipe.autotools` | 拦截层 JSONL |
| Cargo (Rust) | `plugins/systems/cargo` | `ports/rust--rust-lang` | `recipe.cargo` | — |
| Go | `plugins/systems/go` | `ports/golang` | `recipe.go` | — |
| Zig | `plugins/systems/zig` | `ports/zig--ziglang` | `recipe.zig` | 拦截层 JSONL |
| Python | `plugins/systems/python` | `ports/python` | `recipe.python` | 拦截层 JSONL |
| npm (Node.js) | `plugins/systems/npm` | `ports/nodejs` | `recipe.npm` | — |
| 头文件库 | `plugins/recipe` 内置 `recipe.header` | `plugins/systems/cc`（可选 probe TU） | `recipe.header` | probe TU 编译记录 |
| 其余语言 | `plugins/systems/{cabal,dune,dub,fpm,asdf}` | 各自语言工具链 port | `recipe.<name>` | — |

---

## 2. 各构建系统关键行为

### Direct C/C++（`plugins/systems/cc`）

适用于零 CMake/Autotools/Meson 依赖的轻量级原子构建（如 `ports/pkgconf/libpkgconf`、`ports/pkgconf/cli`、`sys-ports/wayland--freedesktop/*`、`sys-ports/util-linux/*`、`sys-ports/ncurses--gnu/*`）：
- 严格从 `plugins/toolchain/c-toolchain` 解析编译器、`ar` 与链接器标志；
- 自动根据目标 OS 插件注入纯相对 `$ORIGIN` / `@loader_path` RPATH 与 `SONAME`/`install_name`；
- 零 `sh`/`xargs`/`ninja` 宿主依赖，Windows/Linux/macOS 全一致。

### CMake（`plugins/systems/cmake`）

- 自动按已安装依赖构造 `CMAKE_PREFIX_PATH`、`CMAKE_INCLUDE_PATH`、`CMAKE_LIBRARY_PATH` 与 `PKG_CONFIG_PATH`；
- **CMake >= 4 自动兼容**：当检测到 CMake 主版本 >= 4 时，自动注入 `-DCMAKE_POLICY_VERSION_MINIMUM=3.5`（同时设置同名环境变量），使声明较老 `cmake_minimum_required` 的上游库无需打补丁即可构建；用户显式传入的 `-D` 优先；
- **`-D` 参数去重**：同名 `-DNAME=VALUE` 自动去重（后者胜出），使 `features:` 与项目 `options.defines` 可干净覆盖菜谱默认值；
- **交叉编译**：按组合目标画像自动生成隔离的 `toolchain.cmake`（含 `CMAKE_SYSTEM_NAME`、`CMAKE_SYSTEM_PROCESSOR`、Clang `--target` 与 `--sysroot`），并支持 `GCPKG_CHAINLOAD_TOOLCHAIN_FILE`。

### Meson（`plugins/systems/meson`）

- 通过 `gcpkg-meson.ini` 注入编译/链接参数与 `cmake_prefix_path`；
- 交叉编译时生成 `gcpkg-cross.ini`（含 `[binaries]`、`[built-in options]`、`[host_machine]`）并通过 `--cross-file` 传入；
- `ports/meson--mesonbuild` 显式依赖 `ports/python`（支持 `mode=external` 与 `mode=source`），无宿主 Python 隐式穿透。

### Autotools & GNU Make（`plugins/systems/{autotools,make}`）

- 显式依赖 `ports/posix-tools`（仅薄封装声明的 POSIX Shell 与 `sed`/`awk`/`grep`/`find`/`diff`/coreutils，不暴露宿主 `/usr/bin` 中其他工具）；
- 通过命令行变量显式传递 `CC`/`CXX`/`AR`/`RANLIB`/`CPPFLAGS`/`LDFLAGS`/`LDLIBS`/`PREFIX`，覆盖上游 Makefile 中写死的 `CC=gcc`；
- 交叉编译时自动生成 `--host=<gnu_triple>` 与 `--build=<host_triple>`。

### 头文件库（`recipe.header`）

- 安装头文件并自动生成带全局防重入守卫的纯相对 `*Config.cmake` 与 `${pcfiledir}/../..` `.pc`；
- 若配置 `header.include`，自动编译一个最小 probe translation unit 并写入 `compile_commands.json`，让 `clangd` 完整识别纯头文件库的包含路径与宏。

---

## 3. 非 C/C++ 构建系统的离线可复现门禁

为防止构建期间静默联网拉取未受 Store 校验的二级依赖，以下构建系统插件默认开启**离线可复现门禁**：

| 插件 | 默认离线门禁参数/环境变量 |
| --- | --- |
| `plugins/systems/cargo` | `--offline --frozen` |
| `plugins/systems/python` | `--no-build-isolation --no-index` |
| `plugins/systems/go` | `GOPROXY=off` / `GOSUMDB=off` |
| `plugins/systems/npm` | `--offline` |

如需在开发期临时允许构建系统联网拉取二级包，显式传入 `--allow-network-build`（或在项目 `gcpkg.yaml` 的 `options:` 中设 `allow_network_build: true`）。

---

## 4. 多构建系统串联

在项目 `gcpkg.yaml` 或 `workspace.yaml` 中可声明多个内层构建系统按顺序串联执行：

```yaml
systems: [conan, cmake]
```

`gcpkg` 会按声明顺序共享同一份注入目录 `.gcpkg/inject/` 与环境 `env`，先执行 `conan` 生成依赖配置，紧接着执行 `cmake` 完成编译与链接。详见 [CONAN.md](CONAN.md) 与 [DEPENDENCY_INJECTION.md](DEPENDENCY_INJECTION.md)。
