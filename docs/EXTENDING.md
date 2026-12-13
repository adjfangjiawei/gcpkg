# 扩展与编写指南（Extending gcpkg）

本指南手把手演示如何编写标准 `schema: 2` 库端口、工具端口、能力插件（`plugins/*`）以及接入全新的操作系统、CPU 架构或硬件加速器——所有扩展均**零改动微内核代码**。

---

## 1. 编写一个标准 C/C++ 库端口（`ports/<name>/`）

每个库端口包含至少三个核心文件（或由脚手架 `gcpkg port <name>` 生成）：

```text
ports/mylib--org/
├── features.yaml        # 静态元数据、modes: 与 features: 唯一真源
├── build.lua            # 构建与安装过程（严禁顶层无条件 require 条件插件！）
├── use.lua              # 主动描述下游如何消费本端口
└── examples/            # 真实调用库 API 的 6 构建系统示例（可选但强烈推荐）
```

### 1.1 `features.yaml`

```yaml
schema: 2
port: ports/mylib--org
version: "1.2.3"
version_range: "1.0.0..1.99.99"
license: "MIT"
homepage: "https://example.com/mylib"
description: "Example C library"
abi_surface: c
url_template: "https://example.com/mylib-{version}.tar.gz"
default_mode: source

modes:
  source:
    source:
      url: "https://example.com/mylib-1.2.3.tar.gz"
      sha256: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
      strip: 1
    build_dependencies:
      - "plugins/acquire/http-tar"
      - "plugins/systems/cmake"
      - "plugins/toolchain/c-toolchain"
      - "plugins/recipe"
    runtime_dependencies:
      - "ports/zlib--madler"

  apt:
    when: { os: "linux" }
    scope: system
    portable: false
    mutates_host: true
    build_dependencies: ["plugins/channels/apt"]
    runtime_dependencies: []
    channel:
      provider: "plugins/channels/apt"
      package: "libmylib-dev"
      provides_features: ["static", "shared"]

features:
  static:
    default: true
    conflicts: ["shared"]
    args: ["-DBUILD_SHARED_LIBS=OFF"]
  shared:
    default: false
    conflicts: ["static"]
    args: ["-DBUILD_SHARED_LIBS=ON"]
```

### 1.2 `build.lua`

> **关键规范**：所有端口/插件脚本在封印的 `_ENV` 中执行（无 `gcpkg.sys`、无全局 `load`），加载同目录或家族辅助脚本使用 `load_local("_common.lua")`，在 `build(ctx)` 激活分支内通过 `ctx.use("plugins/...")` 按需获取依赖插件。

```lua
return {
    build = function(ctx)
        if ctx.mode == "apt" then
            local apt = ctx.use("plugins/channels/apt")
            return apt.install_pkg(ctx, ctx.mode_def.channel, {
                version_range = ctx.doc and ctx.doc.version_range,
            })
        end

        local recipe = ctx.use("plugins/recipe")
        local spec = recipe.cmake({
            cmake = {
                defines = {
                    BUILD_TESTING = "OFF",
                    CMAKE_INSTALL_LIBDIR = "lib",
                },
            },
            exports = {
                includes = { "@PREFIX@/include" },
                libdirs = { "@LIBDIR@" },
                libs = { "mylib" },
            },
        })
        return spec.build(ctx)
    end,
}
```

### 1.3 `use.lua`

```lua
local util = require("gcpkg.util")

return {
    activate = function(_, env, manifest)
        if manifest and manifest.prefix then
            env.MYLIB_PREFIX = manifest.prefix
        end
    end,
}
```

### 1.4 校验与试装

```bash
PORTS="./plugins:./sys-ports:./ports"
gcpkg check --ports "$PORTS"
gcpkg graph ports/mylib--org --ports "$PORTS"
gcpkg install --ports "$PORTS" ports/mylib--org
```

---

## 2. 编写大型多模块原子家族

拆解大型上游仓库（如 LLVM、FFmpeg、OpenSSL、Abseil、GLib、util-linux、ncurses）时，严格遵守以下模式：
1. **外置静态平台宏**：将平台宏与组件规则表写入家族根目录 `platform_macros.yaml`，按分层特征继承（`base → posix → kernel → os → libc → bits → endian → family → arch`）经 `atomic.resolve_platform_macros(table, prof)` 自动合并；
2. **家族构建引擎 `_common.lua`**：同族子包统一通过 `load_local("../_common.lua")` 引入（`_common.lua` 自动纳入构建指纹）；
3. **定向解压与轻量单组件构建**：在每个子包 `modes.source.source.extract_paths` 仅解压本组件所需源码与头文件，使用 `plugins/systems/cc` 或生成的极简单组件 `CMakeLists.txt` 构建；**严禁运行上游顶层巨型配置脚本，严禁在 `post_install` 删除兄弟库/`bin/`/`.pc`**（`gcpkg check` 通过 `E_ATOMIC_MONOLITH_CONFIGURE` 与 `E_ATOMIC_PRUNE_FORBIDDEN` 硬拦截）；
4. **纯相对可重定位导出**：使用 `recipe.atomic.write_cmake_config(...)`（带全局防重入守卫、`IMPORTED_SONAME` 与纯相对 `PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../<dep-key>/..."`）与 `recipe.atomic.write_pc(...)`（`prefix=${pcfiledir}/../..`），共享库统一设 `VERSION`/`SOVERSION` 与 `$ORIGIN` / `@loader_path` RPATH；
5. **6 构建系统真实 API 示例**：在 `examples/01-basic/` 中提供真实调用核心 API 并断言结果的 `gcpkg.yaml`、`src/main.*`、`build.lua`、`CMakeLists.txt`、`meson.build`、`BUILD.gn` + `.gn` + `gn/`（切勿命名 `build/`）、`Makefile` 与 `build.sh`。

---

## 3. 编写能力插件（`plugins/<category>/<name>/`）

任何能力（新下载器、新解压器、新 VCS、新构建系统、新 Store 协议、新 CLI 命令、新 OS/架构/硬件 ABI 轴）均为标准端口，包含 `features.yaml` + `build.lua` + `plugin.lua`。

### `features.yaml`

```yaml
schema: 2
port: plugins/acquire/my-http
version: "1.0.0"
provides:
  - "@http"
cache_impact: transport
default_mode: default
permissions:
  net: true
  exec: true
plugin:
  entry: "share/gcpkg/plugin.lua"
modes:
  default:
    build_dependencies: []
    runtime_dependencies:
      - "plugins/acquire/proxy"
      - "ports/curl"
features: {}
```

### `build.lua`

```lua
return {
    build = function(ctx)
        return ctx.install_plugin_files({ "plugin.lua" })
    end,
}
```

### `plugin.lua`（无全局副作用的纯作用域工厂）

```lua
return {
    init = function(scope, manifest)
        local proxy = scope:use("plugins/acquire/proxy")
        local curlDep = scope:dep("ports/curl")
        local curlBin = curlDep.bin_map and curlDep.bin_map.curl

        local api = {
            download = function(url, dstPath, opts)
                local pEnv = proxy.env_for(url, opts)
                scope:exec({ curlBin, "-fsSL", "-o", dstPath, url }, {
                    env = pEnv,
                    clean_env = true,
                    log = opts and opts.log,
                })
                return dstPath
            end,
        }

        return {
            api = api,
            services = { http = { my_http = { name = "my-http", impl = api, priority = 20 } } },
        }
    end,
}
```

使用自定义插件无缝替换全局 `@http` 提供者：

```bash
gcpkg install --ports ./my-plugins:./plugins:./sys-ports:./ports \
  --provider @http=plugins/acquire/my-http \
  ports/zlib--madler
```

---

## 4. 接入全新 OS、CPU 架构或硬件加速器（0 行改动核心）

目标画像采用正交因子分解（`binfmt × os × arch × libc × stdlib × hw`），新增任意平台或硬件只需添加 1 个自包含插件目录：

- **新增 OS**（如 `plugins/os/haiku/`）：声明 `provides: ["@os"]` 与 `runtime_dependencies: ["plugins/binfmt/elf"]`，自带 `facts.yaml`（`os`/`kernel`/`posix`/`shared_ext`/`llvm_triple_template`）与 `plugin.lua`（实现 `rpath_flags`、`verify_macros` 与 `abi_axes` 的 `probe_host`/`inspect_artifact`/`slot_key_part`/`compare_host`/`needs_relocate`）；
- **新增 CPU 架构**（如 `plugins/arch/sparc64/`）：声明 `provides: ["@arch"]`，自带 `facts.yaml`（`family`/`bits`/`endian`/`isa_ranks`/`llvm_arch`）与 `plugin.lua`（实现 `compiler_flags(isa)`、`verify_macros` 与 `abi_axes`）；
- **新增硬件/加速器**（如 `plugins/hw/ascend/`）：声明 `provides: ["@hw:ascend"]`，自带 `facts.yaml` 与 `plugin.lua`（实现设备驱动探测与专用 ABI 轴）。

启用方式：通过 `--target="os=freebsd,arch=ppc64le,libc=freebsd-libc,stdlib=libc++"` 或 `--target="...,hw=ascend"` 直接组合，自动参与四元组 DAG、输入寻址 `slot_key` 与全轴 ABI 校验。

---

## 5. `build(ctx)` 与 `scope` 核心沙箱接口速查

| 接口 | 说明 |
| --- | --- |
| `ctx.dep(portIdOrCap)` | 获取声明依赖闭包内已安装 manifest（含 `prefix`、`bin_map`、`binaries`、`includes`、`libdirs`、`libs`、`key`、`abi`） |
| `ctx.use(portIdOrCap)` | 获取声明依赖闭包内已安装插件的 `api` 表（未声明报 `E_UNDECLARED_PLUGIN_DEPENDENCY`） |
| `ctx.has(portIdOrCap)` | 判断某插件或 `@capability` 是否在当前依赖闭包内 |
| `ctx.service(cat, name)` | 在当前作用域内检索服务 |
| `ctx.plugin(portId)` | 校验全轴 ABI 后加载依赖闭包内已安装的原生 `.so` 插件 |
| `ctx.fs` | 经读写边界与 symlink 逃逸检查的权限代理文件系统 |
| `ctx.exec(argv, opts)` / `ctx.capture(argv, opts)` | 强制 `clean_env = true` 且 `PATH` 仅包含已安装依赖 `binaries` 的进程执行原语（支持 `limits = { memory_mb, cpu_seconds, max_fds, max_pids }`） |
| `ctx.secret(name)` | 读取 `permissions.secrets` 授权密钥并自动脱敏 |
| `ctx.install_plugin_files(list)` | 微内核纯文件安装原语，将插件脚本/YAML 安装到 `<prefix>/share/gcpkg/` |
| `load_local(relPath)` | 在当前封印 `_ENV` 内加载同端口或同家族目录的辅助 Lua 脚本 |
