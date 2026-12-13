# 依赖注入（Dependency Injection）

`gcpkg inject` 与 `gcpkg build` / `gcpkg workspace build` 将当前项目（及工作区上游仓库）的全部已安装依赖，统一渲染为各种构建系统原生可读的配置文件。默认输出至 `<project>/.gcpkg/inject/`，不会污染项目源码树。

```bash
PORTS="./plugins:./sys-ports:./ports"

# 为项目生成指定构建系统的注入文件
gcpkg inject apps/demo --system=cmake --ports "$PORTS"
gcpkg inject apps/demo --system=meson --ports "$PORTS"
gcpkg inject apps/demo --system=conan,cmake --ports "$PORTS"
```

> 注入阶段只激活当前 Store 中已安装的对应构建系统或渠道插件；命令行传入 `--system=<X>` 或 `gcpkg.yaml` 声明 `systems: [<X>]` 时，会先确保对应的 `plugins/systems/<X>`（或 `plugins/channels/conan`）已安装至 Store。

---

## 1. 生成的注入文件一览

| 文件 | 适用工具 | 内容与用途 |
| --- | --- | --- |
| `gcpkg-toolchain.cmake` | CMake | 工具链、依赖 `CMAKE_PREFIX_PATH`、已有用户 toolchain 的 chain-load（`GCPKG_CHAINLOAD_TOOLCHAIN_FILE`） |
| `gcpkg-cache.cmake` | CMake | 初始缓存变量（含 `CMAKE_EXPORT_COMPILE_COMMANDS=ON`、`CMAKE_PREFIX_PATH`、`CMAKE_C/CXX_STANDARD_LIBRARIES`） |
| `gcpkg-meson.ini` | Meson | Native file：编译/链接参数、`cmake_prefix_path` 与 `pkg_config_path` |
| `gcpkg-cross.ini` | Meson（交叉编译） | `[binaries]`、交叉标志与 `[host_machine]`，通过 `--cross-file` 传入 |
| `gcpkg-gn.gni` / `gcpkg-gn-args.gn` | GN | 暴露 `gcpkg_include_dirs`、`gcpkg_lib_dirs`、`gcpkg_libs`、`gcpkg_defines` 等 GN 变量 |
| `gcpkg-flags.mk` | GNU Make | 原生 Make 变量（`GCPKG_CPPFLAGS`/`CFLAGS`/`CXXFLAGS`/`LDFLAGS`/`LDLIBS`），供 `-include` 引入 |
| `gcpkg-env.sh` | 通用 Shell / 任意工具 | 导出 `GCPKG_*` 路径与编译/链接标志 |
| `gcpkg-conan-env.sh` / `gcpkg-conan.sh` / `gcpkg-conan.json` | Conan（安装 `plugins/channels/conan` 时生成） | `CONAN_*` 环境变量、`CONAN_CMD` 封装脚本与完整 JSON 依赖清单 |
| `gcpkg-deps.json` | 任意脚本/IDE/自定义工具 | 通用结构化 JSON 依赖清单（含每个依赖的 `key`、`prefix`、`includes`、`libdirs`、`libs`、`defines`） |
| `pkgconfig/` | pkg-config / pkgconf | 汇总所有已安装依赖的 `.pc` 相对路径链接 |

---

## 2. 注入环境变量参考

`gcpkg-env.sh` 与内层构建子进程环境自动导出以下标准变量：

| 分类 | 变量名 |
| --- | --- |
| 项目与目录 | `GCPKG_ROOT`、`GCPKG_PROJECT_DIR`、`GCPKG_INJECT_DIR`、`GCPKG_BUILD_DIR`、`GCPKG_INSTALL_PREFIX`、`GCPKG_COMPILE_COMMANDS` |
| 目标画像与交叉编译 | `GCPKG_TARGET_PROFILE`、`GCPKG_SYSROOT`、`GCPKG_COMPILER_FLAGS` |
| 搜索路径 | `GCPKG_PREFIX_PATH`、`GCPKG_CMAKE_PREFIX_PATH`、`GCPKG_INCLUDE_PATH`、`GCPKG_LIBRARY_PATH`、`GCPKG_BINARY_PATH`、`GCPKG_PKG_CONFIG_PATH` |
| 注入文件路径 | `GCPKG_CMAKE_TOOLCHAIN_FILE`、`GCPKG_CMAKE_CACHE_FILE`、`GCPKG_MESON_NATIVE_FILE`、`GCPKG_MESON_CROSS_FILE`、`GCPKG_GN_GNI`、`GCPKG_GN_ARGS_FILE`、`GCPKG_MAKE_FLAGS_FILE`、`GCPKG_DEPS_JSON`、`GCPKG_ENV_FILE` |
| 编译与链接标志 | `GCPKG_CPPFLAGS`、`GCPKG_CFLAGS`、`GCPKG_CXXFLAGS`、`GCPKG_LDFLAGS`、`GCPKG_LDLIBS` |
| 逐依赖/逐项目前缀 | `GCPKG_DEP_PREFIX_<NAME>`、`GCPKG_PROJECT_PREFIX_<NAME>` |

安装并启用 `plugins/channels/conan` 时，由 Conan 插件额外导出对应的 `CONAN_*` 变量（详见 [CONAN.md](CONAN.md)）。

---

## 3. 在各构建系统中使用注入文件

### CMake

```bash
cmake -S . -B build -G Ninja -C .gcpkg/inject/gcpkg-cache.cmake
cmake --build build -j
```

- 已安装依赖的纯相对 `*Config.cmake` 通过 `CMAKE_PREFIX_PATH` 自动被 `find_package(<Pkg> CONFIG REQUIRED)` 发现；
- 若项目原本带有自定义 `-DCMAKE_TOOLCHAIN_FILE=...`，会自动通过 `GCPKG_CHAINLOAD_TOOLCHAIN_FILE` 链式加载而不覆盖；
- 静态库按拓扑顺序写入，确保无未定义符号。

### Meson

```bash
meson setup build --native-file .gcpkg/inject/gcpkg-meson.ini
# 交叉编译时额外附加：
meson setup build --native-file .gcpkg/inject/gcpkg-meson.ini --cross-file .gcpkg/inject/gcpkg-cross.ini
ninja -C build
```

### GN + Ninja

在 `BUILD.gn` 中直接引入 `.gcpkg/inject/gcpkg-gn.gni`，或在构建目录加载 `gcpkg-gn-args.gn`：

```bash
gn gen build --args="$(cat .gcpkg/inject/gcpkg-gn-args.gn)" --export-compile-commands
ninja -C build
```

> **Windows 提示**：GN 项目存放工具链规则的目录应命名为 `gn/`，避免命名为 `build/`（Windows 大小写不敏感环境中易与 `.gitignore` 中的 `build/` 规则冲突）。

### GNU Make

在 `Makefile` 中引入或命令行加载：

```makefile
-include .gcpkg/inject/gcpkg-flags.mk
CPPFLAGS += $(GCPKG_CPPFLAGS)
LDFLAGS  += $(GCPKG_LDFLAGS)
LDLIBS   += $(GCPKG_LDLIBS)
```

### 自定义脚本 / 任意语言工具

直接 `source .gcpkg/inject/gcpkg-env.sh` 或读取 `.gcpkg/inject/gcpkg-deps.json` 获取每个依赖的精确 `prefix`、`includes`、`libdirs`、`libs` 与 `binaries`。

---

## 4. 统一编译数据库（`compile_commands.json`）

`gcpkg build` 自动按优先级合并以下 4 类编译记录并归一化源文件路径：
1. `plugins/toolchain/compdb` 采集的编译拦截 JSONL；
2. CMake / Meson / GN / Ninja 原生导出的 `compile_commands.json`；
3. 各已安装依赖在 manifest 中记录的 `compdb_files`；
4. 托管工作区中上游仓库的 compdb。

单项目模式输出至 `<project>/compile_commands.json` 与 `.clangd`；工作区模式输出至工作区根目录，同时在 `.gcpkg/compdb/<repo>.json` 保留各仓库副本。
