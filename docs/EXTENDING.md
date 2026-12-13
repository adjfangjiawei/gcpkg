# 编写 port

每个库占一个目录，只包含两个文件：

```text
ports/<name>/build.lua
ports/<name>/features.yaml
```

可以从模板开始：

```bash
gcpkg port new mylib
gcpkg check --ports ./ports
gcpkg graph mylib --ports ./ports
gcpkg install mylib --ports ./ports
```

## features.yaml（静态元数据唯一真源）

所有静态元数据（`port`、`version`、`version_range`、`license`、`homepage`、`description`、`abi_surface`、`stdlib_support`、`compat_ring`、`driver_binding`、`source`、`dependencies`、`build_dependencies`、`runtime_dependencies`、`executable`、`run_mode`、`channels`、`options`、`features`）一律声明在 `features.yaml` 中，由内核自动水合到 `spec` 与 `ctx`；**严禁在 `build.lua` 中硬编码静态描述信息**，且必须显式声明所需构建系统（如 `systems/cmake`、`systems/meson`、`systems/gn`、`systems/make`、`systems/autotools`）与安装渠道（`channels/*`）：

```yaml
schema: 1
port: mylib--org
version: "1.2.3"
version_range: "1.0.0..1.99.99"
license: "MIT"
homepage: "https://example.com/mylib"
description: "Short description"
abi_surface: c
url_template: "https://example.com/mylib-{version}.tar.gz"
source:
  url: "https://example.com/mylib-1.2.3.tar.gz"
  sha256: "64-hex-character-sha256"
  strip: 1
dependencies: ["zlib--madler"]
channels:
  apt: "libmylib-dev"
  dnf: "mylib-devel"
  brew: "mylib"
  pacman: "mylib"
  vcpkg: "mylib"

features:
  static:
    default: true
    description: "Build static library"
    args: ["-DBUILD_SHARED_LIBS=OFF"]
    conflicts: ["shared"]
  shared:
    default: false
    description: "Build shared library"
    args: ["-DBUILD_SHARED_LIBS=ON"]
    conflicts: ["static"]
  cmake:
    default: true
    description: "Build via CMake + Ninja"
    requires: ["systems/cmake"]
    conflicts: ["system", "apt", "dnf", "brew", "pacman", "vcpkg"]
  system:
    default: false
    description: "Install via auto-detected OS channel (scope=system)"
    requires: ["channels/system"]
    conflicts: ["cmake", "apt", "dnf", "brew", "pacman", "vcpkg"]
```

## build.lua（纯构建过程）

`build.lua` 只描述构建逻辑与导出表，静态元数据由内核从 `features.yaml` 自动水合：

```lua
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            BUILD_TESTING = "OFF",
            CMAKE_BUILD_TYPE = "Release",
            CMAKE_INSTALL_LIBDIR = "lib",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "mylib" },
        binaries = {},
    },
}
```

`@PREFIX@` 展开为本次安装 prefix；`@LIBDIR@` 展开为 `lib` 或 `lib64`。`exports` 中的函数会在构建后按 `ctx` 求值。对于 `recipe.header` 纯头文件库，内核会自动生成可重定位的 `lib/pkgconfig/<slug>.pc` 与 `lib/cmake/<slug>/<slug>Config.cmake` 导出，支持 CMake / Meson / GN / Makefile / Shell 全构建系统消费。

## 声明式 recipe

`gcpkg.recipe` 提供以下构建类型：

| 函数 / kind | 适用上游 | 主要配置 |
| --- | --- | --- |
| `recipe.cmake` | CMake | `cmake.defines`、`cmake.args`、`cmake.generator`、`cmake.jobs` |
| `recipe.meson` | Meson | `meson.options`、`meson.args`、`meson.libdir` |
| `recipe.autotools` | Autotools | `autotools.args`、`autotools.install_target` |
| `recipe.make` | 手写 Makefile | `make.vars`、`make.targets`、`make.install_target` |
| `recipe.gn` | GN + Ninja | `gn.args`、`gn.targets`、`gn.gn`、`gn.ninja` |
| `recipe.python` | setup.py / pip | `python.args`、`python.mode` |
| `recipe.cargo` | Rust crate | `cargo.args` |
| `recipe.header` | 纯头文件库 | `header.headers`、`header.include`、`header.flags` |

`recipe.header` 会把指定头文件复制到 `<prefix>/include`，把 `license_files` 复制到 `<prefix>/share/doc/<name>`，自动生成可重定位的 `.pc` 与 `*Config.cmake` 导出（如未自建），并编译一个生成的 probe translation unit，使编译数据库包含该库的真实编译命令。`prelude` 可加入需要先包含的标准头，`cxx = false` 可切换为 C probe。

## examples/（统一 6 构建系统示例）

每个库及其原子子包都应提供 `examples/` 目录，只依赖该最小原子包本身，并在同一示例目录内提供 `gcpkg.yaml`、`src/main.*`、`build.lua`、`CMakeLists.txt`、`meson.build`、`BUILD.gn` + `.gn` + `gn/`（切勿命名为 `build/`）、`Makefile` 与 `build.sh`。

GN 构建通过 `recipe.gn` / `gcpkg.build.gn` 接入；`gn gen --export-compile-commands` 与 `ninja` 产生的原生 compdb 会合并到统一数据库。

## 自定义步骤

```lua
port.pre_build = function(ctx)
    ctx.exec({ "autoreconf", "-fi" }, { cwd = ctx.src, log = ctx.log })
end

port.post_install = function(ctx)
    local fs = require("gcpkg.fs")
    local util = require("gcpkg.util")
    local doc = util.join(ctx.prefix, "share", "doc", "mylib")
    fs.mkdirs(doc)
    ctx.exec({ "cp", "-a", util.join(ctx.src, "LICENSE"), doc }, { log = ctx.log })
end

port.build = function(ctx)
    -- 完全自定义构建；返回 exports 表
end
```

`ctx` 提供 `src`、`build_dir`、`prefix`、`exec`、`log`、`env`、`jobs`、`compiler`、`record`、`feature_args()`、`all_dependencies` 等字段。`ctx.compiler.cc/cxx` 是实际选中的 clang；`ctx.env` 已包含 target/sysroot flags 与 `GCPKG_COMPILER_FLAGS`，拦截层会把这些 flags 注入真实编译器 argv 并写进 compdb。自定义 `build(ctx)` 仍需返回 `includes`、`libdirs`、`libs`、`binaries` 与可选 `compdb_files`。

## 编译期/运行期依赖分离与可执行插件 Port

- **依赖分离**：在 `features.yaml` 中可使用 `build_dependencies` / `build_requires`（仅编译期可见，不进入运行期 `LD_LIBRARY_PATH` 与运行期迁移闭包）和 `runtime_dependencies` / `runtime_requires`（仅运行期与迁移期有效）；传统 `dependencies` / `requires` 同时用于编译期与运行期。
- **可执行 Port 与原生 `.so` 插件**：声明 `executable: true` 与 `run_mode: service | task`，在 `build.lua` 中实现 `run = function(ctx) ... end`（通过 `ctx.plugin("<port>")` 零重编译调用已注册的原生 `.so` 插件、`ctx.ready({...})` 发布服务端点、`ctx.service("<svc>")` 发现上游服务）。完整编写与 `gcpkg run` 编排指南见 [PLUGINS_AND_RUNTIME.md](PLUGINS_AND_RUNTIME.md)。
- **大仓原子化标杆**：参考 `ports/abseil/_common.lua`（CMake 原子子包 + 聚合 `abslConfig.cmake`）与 `ports/ffmpeg/_common.lua` + `platform_macros.yaml`（纯 Lua `check_deps` + 单组件 `atomic.mk`，零 `./configure` 与根 `Makefile`）。

## 特性与多版本（features.yaml）

`args` 会追加到 recipe 的构建参数。`requires` / `build_requires` / `runtime_requires` 可引入条件依赖（如 `systems/cmake`、`channels/apt`、`nv-codec-headers--ffmpeg`）；`conflicts` 阻止互斥特性；`provides`、`defines`、`env` 可按需使用。伞包（`recipe.meta {}` 或零重编聚合 `Config.cmake`）的 `dependencies` 保持为空 `[]`，全部子模块显式列在 `features:` 中。

多版本 port 在 `features.yaml` 中声明 `versions:`，每个版本给出独立 `source.url` 与 `source.sha256`，也可以覆盖 `dependencies`。`gcpkg versions PORT` 列出可用版本，`PORT@VERSION` 选择指定版本。

## 外部 SDK 与系统组件

需要登录或专有 SDK 的库可以写成 `gcpkg.build.external` 声明式 port，用环境变量指向本机已安装的 SDK。`gcpkg externals` 会列出这些 port 与所需变量。系统 `-dev` 包通过 `pkgconfig` backend 接入，不下载源码。

## 维护清单

仓库的 `tools/*-catalog.tsv` 保存了批量 port 的来源、版本、校验值、URL 与描述；`tools/gen-*-ports.py` 从清单生成标准两文件 port。新增单个库时直接写两个文件即可；批量新增时保持清单与生成脚本一致，并用以下命令检查：

```bash
gcpkg check --ports ./ports
gcpkg graph mylib --ports ./ports
gcpkg install mylib --ports ./ports --no-cache
```

port 文件只描述上游来源和构建选项，不写本机专用路径，不修改上游源码。
