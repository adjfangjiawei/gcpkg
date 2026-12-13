# Conan 集成指南（Conan）

`gcpkg` 支持通过显式插件 **`plugins/channels/conan`** 将 Conan 作为项目的内层包管理器，并与 CMake、Meson、GN 等构建系统无缝串联。

- **外层 `gcpkg`**：管理多仓库 Git 同步、跨项目依赖拓扑、公共/私有 Store 端口、注入文件与统一 `compile_commands.json`；
- **内层 `Conan`**：继续管理项目自身的 `conanfile.py`、`conanfile.txt` 与 `conan.lock`，不改写项目的 Conan 配置文件。

```text
外层 gcpkg                            内层项目
──────────────────────────────       ──────────────────────────────
Store 端口 / 多仓库同步 / 拓扑排序    conanfile.py / conanfile.txt / conan.lock
.gcpkg/inject/gcpkg-conan.json  ──▶  Conan 安装与生成器
CONAN_* 环境变量 + gcpkg-env.sh  ──▶  CMake / Meson / GN 编译与链接
```

---

## 1. 前置安装

`plugins/channels/conan` 显式依赖 `sys-ports/conan-cli`（通过 `plugins/channels/external` 薄封装宿主机 `conan` 可执行文件，绝不静默穿透宿主 `/usr/bin`）。

```bash
PORTS="./plugins:./sys-ports:./ports"

# 安装工作区管理与 Conan 渠道插件
gcpkg install --ports "$PORTS" plugins/workspace plugins/channels/conan
```

若使用 `gcpkg build --system=conan,cmake`，`plugins/workspace` 也会在构建前自动确保 `plugins/channels/conan` 与 `plugins/systems/cmake` 已安装至 Store。

---

## 2. 项目与工作区配置

在 `gcpkg.yaml` 或 `workspace.yaml` 中显式声明系统串联顺序：

```yaml
systems: ["conan", "cmake"]

# 简写形式：单条 Conan 命令
conan_cmd: ["conan", "install", ".", "--output-folder=@build@", "--build=missing"]
```

或多步自定义命令：

```yaml
systems: ["conan", "cmake"]

commands:
  conan:
    - ["conan", "install", ".", "--output-folder=@build@"]
    - ["conan", "build", ".", "--output-folder=@build@"]
  cmake:
    - ["cmake", "-S", "@src@", "-B", "@build@", "-C", "@cache@"]
    - ["cmake", "--build", "@build@", "-j", "@jobs@"]
```

也可通过环境变量或命令行覆盖：

```bash
export CONAN_CMD="conan install . --output-folder=@build@"
gcpkg build apps/demo --system=conan,cmake --ports ./plugins:./sys-ports:./ports
```

### 支持的命令占位符（Tokens）

`@src@`、`@build@`、`@prefix@`、`@inject@`、`@project@`、`@root@`、`@jobs@`、`@toolchain@`、`@cache@`、`@native@`、`@gni@`、`@gnargs@`、`@makeflags@`、`@deps@`、`@env@`、`@conan@`、`@conan-json@`、`@conan-env@`、`@compdb@`、`@cc@`、`@cxx@`。

---

## 3. 生成的注入文件与环境变量

启用 `plugins/channels/conan` 后，会在 `.gcpkg/inject/` 中生成以下 Conan 专属注入文件（与 CMake/Meson/GN 共享同一份依赖数据）：

| 文件 | 说明 |
| --- | --- |
| `gcpkg-conan.json` | 包含 `inner_package_manager: "conan"`、目录路径、目标画像、编译标志、依赖列表与跨项目信息的完整 JSON 清单 |
| `gcpkg-conan-env.sh` | 导出全套 `CONAN_*` 与 `GCPKG_*` 环境变量 |
| `gcpkg-conan.sh` | `CONAN_CMD` 的薄封装脚本 |

导出的 `CONAN_*` 环境变量：

| 类别 | 变量 |
| --- | --- |
| 目录位置 | `CONAN_ROOT`、`CONAN_PROJECT_DIR`、`CONAN_INJECT_DIR`、`CONAN_INSTALL_PREFIX` |
| 清单与数据库 | `CONAN_DEPS_JSON`、`CONAN_ENV_FILE`、`CONAN_COMPILE_COMMANDS` |
| 构建系统文件 | `CONAN_CMAKE_TOOLCHAIN_FILE`、`CONAN_MESON_NATIVE_FILE`、`CONAN_GN_GNI`、`CONAN_MAKE_FLAGS_FILE` |
| 依赖搜索路径 | `CONAN_PREFIX_PATH`、`CONAN_INCLUDE_PATH`、`CONAN_LIBRARY_PATH`、`CONAN_BINARY_PATH`、`CONAN_PKG_CONFIG_PATH` |
| 编译与链接标志 | `CONAN_CPPFLAGS`、`CONAN_CFLAGS`、`CONAN_CXXFLAGS`、`CONAN_LDFLAGS`、`CONAN_LDLIBS` |
| 逐依赖前缀 | `CONAN_DEP_PREFIX_<NAME>` |

---

## 4. 作为端口外部渠道使用（`mode=conan`）

对于同时提供 Conan 渠道模式的端口，可直接通过 `--mode=conan` 导入并由 `plugins/channels/conan` 进行包级隔离投影（仅投影目标包文件，不暴露宿主全局目录）与纯 Lua 二进制 ABI 校验：

```bash
gcpkg install --mode=conan --ports ./plugins:./sys-ports:./ports ports/zlib--madler
```
