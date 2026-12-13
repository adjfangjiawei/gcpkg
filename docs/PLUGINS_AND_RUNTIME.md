# 插件运行时与可执行 Port（`gcpkg run`）

除包与工作区管理外，`gcpkg` 还是一个**微内核插件宿主运行时**：任何 port 都可以将自身声明为**可执行插件**（`task` 或长期运行的 `service`），并可携带编译期原生动态库（`.so` / `.dylib` / `.dll`）。安装时编译并注册进 Store，运行时按依赖组合直接调度，零重编译、零系统库穿透。

---

## 1. 纯净微内核与插件总线

`gcpkg` 的核心引擎严格收敛在 `lua/` 下的 17 个平台无关微内核文件中，通过 `gcpkg.bus` 与 `gcpkg.providers` 动态激活并加载 `core-ports/` 及外部 `--ports` 目录下的插件：

- **模块与能力注册**：插件通过同目录 `plugin.lua` 的 `activate(bus, dir, portId)` 注册 CLI 命令、Lua 模块（如 `gcpkg.port`、`gcpkg.recipe`、`gcpkg.relocate`）、构建系统适配器、安装渠道、下载/解压器或 ABI 探测轴。
- **动态 ABI 轴扩展**：核心 `lua/gcpkg/abi.lua` 仅提供通用的偏序比对与门禁框架；具体硬件或语言 ABI（如 `core-ports/plugins/c-toolchain/` 的 libc/C++ stdlib 轴、`ports/nvidia/plugin.lua` 的 `cuda` Ring-3 驱动轴）均通过 `abi.register_axis(name, spec)` 动态挂载，无需修改内核。

---

## 2. 编译期与运行期依赖严格分离

在 `features.yaml` 中，port 可精确区分**编译期依赖**与**运行期依赖**（传统 `dependencies` / `requires` 仍向后兼容，表示编译期与运行期共用）：

```yaml
build_dependencies:
  - "ffmpeg/avcodec[cuvid]"
  - "ffmpeg/swscale"
  - "ffmpeg/avutil[cuvid]"
runtime_dependencies:
  - "vp-transport--test"
  - "nvidia"
```

特性级别同样支持 `build_requires` 与 `runtime_requires`：

```yaml
features:
  cuvid:
    default: false
    description: "Enable NVIDIA NVDEC via gcpkg-managed headers"
    requires: ["ffmpeg/avutil[cuvid]"]
    build_requires: ["nv-codec-headers--ffmpeg"]
```

隔离语义：
- **构建阶段**：`build_dependencies`（非 `tool` 表面）与 `dependencies` 均进入 `ctx.includes` / `ctx.libdirs` / `ctx.all_dependencies`，确保编译器可见头文件与静态库。
- **Manifest 记录**：`manifest.build_deps` 与 `manifest.runtime_deps` 分别落盘。
- **运行阶段（`gcpkg run`）**：仅收集 `runtime_deps` 传递闭包构造运行期 `LD_LIBRARY_PATH` / `PATH` 与 `ctx.runtime_dependencies`；静态链接完毕的编译期库不会被拉入运行环境。
- **跨 Store 迁移（`gcpkg migrate`）**：按运行期闭包迁移时，仅迁移 `runtime_deps` 及其自身产物，彻底剥离编译期依赖（如 `cmake`、`ninja`、静态中间库、纯头文件包）。

---

## 3. 编译期原生动态库插件（`gcpkg.plugins`）

Port 可在 `build(ctx)` 阶段将 C / C++ / CUDA 源码编译为原生共享库，并通过返回值中的 `native_plugin`（或 `native_plugins` 数组）自动注册到 Store 插件索引（`<store>/.gcpkg/installed-plugins.json`）：

```lua
local util = require("gcpkg.util")
local plugins = require("gcpkg.plugins")

local PLUGIN_SPEC = {
    name = "my_codec",
    entrypoint = "gcpkg_open_my_codec",
    abi_mode = "gcpkg_vtable",        -- "gcpkg_vtable"（推荐，与宿主 Lua ABI 解耦）或 "lua_capi"
    exports = { "encode", "decode" }, -- 显式导出函数白名单（由 Lua 脚本控制）
    abi_surface = "c",
}

return {
    build = function(ctx)
        local rt = plugins.runtime_abi()
        local outSo = util.join(ctx.prefix, "lib", "libmy_codec" .. (rt.ext or ".so"))
        plugins.build_and_load({
            name = PLUGIN_SPEC.name,
            entrypoint = PLUGIN_SPEC.entrypoint,
            abi_mode = PLUGIN_SPEC.abi_mode,
            exports = PLUGIN_SPEC.exports,
            lang = "c",
            sources = { util.join(ctx.port_dir, "src", "my_codec.c") },
            includes = ctx.includes or {},
            output = outSo,
            log = ctx.log,
            register = false,
        })
        return {
            libdirs = { util.join(ctx.prefix, "lib") },
            native_plugin = util.merge(PLUGIN_SPEC, { path = outSo }),
        }
    end,
}
```

关键保障：
1. **双 ABI 模式**：默认推荐 `gcpkg_vtable`（经由 C++ 宿主版本化虚表调用，避免插件直接链接特定 Lua 符号）；同时支持原生 `lua_capi`。
2. **加载前全轴 ABI 校验**：`plugins.load` / `plugins.use` 在 `dlopen` 前调用 `plugins.check_abi` 经由所有已注册 ABI 轴验证二进制兼容性（对 `compat_ring >= 3` 的硬件/驱动插件自动触发完整宿主驱动探测）。
3. **跨 Store 自动重定位**：`gcpkg relocate` / `gcpkg migrate` 会同步重写 manifest 中的 `native_plugin.path` 与 `native_plugins[*].path`，迁移后目标 Store 可直接零重编译加载。
4. **下游直接复用**：任何依赖该插件的 port 在 `run(ctx)` 中直接调用 `local mod = ctx.plugin("<port-name>")` 即可按 O(1) 索引加载已编译 `.so`，**绝不触发重编译**。

---

## 4. 可执行 Port 与 `gcpkg run` 多 Store 编排

### 4.1 声明与实现

在 `features.yaml` 中标记可执行属性与运行模式：

```yaml
executable: true
run_mode: service    # "service"（常驻后台服务）或 "task"（前台一次性任务）
```

在 `build.lua` 中提供 `run = function(ctx) ... end`：
- `ctx.plugin(portName)`：加载自身或已安装运行期依赖的原生插件。
- `ctx.ready(infoTable)`：仅 `service` 模式调用，向编排器发布就绪元数据（如 `{ service = "...", host = "127.0.0.1", port = boundPort }`），随后进入服务循环。
- `ctx.service(serviceName)`：获取上游已就绪 `service` 发布的端点信息（按启动顺序逐级传递），实现免硬编码端口的自动串联。
- `ctx.option(key, default)`：读取 `-o PORT:KEY=VAL` 或 `features.yaml` 中的选项默认值。
- `ctx.store` / `ctx.manifest` / `ctx.runtime_dependencies` / `ctx.log`：当前隔离 Store 上下文。

### 4.2 先安装、后运行（严格契约）

`gcpkg run` **默认不隐式触发编译安装**：目标 port 或其任意传递 `runtime_dependencies` 未安装在对应 `--store` 中时，立即报错 `E_NOT_INSTALLED` / `E_RUNTIME_DEP_MISSING` 并给出确切安装命令。如需一键补装，显式传入 `--install`。

```bash
# 1. 在构建 Store 编译并安装全部组件插件（支持多 --ports 目录与一次安装多个 port）
gcpkg install --store ./stores/build \
  --ports ./my-plugins/ports --ports ./ports \
  my-transport my-decoder my-filter my-driver

# 2. 按运行期闭包分别迁移到独立运行期 Store（不含任何编译期依赖）
gcpkg migrate --from ./stores/build --to ./stores/s_filter  --pkg my-filter
gcpkg migrate --from ./stores/build --to ./stores/s_decoder --pkg my-decoder
gcpkg migrate --from ./stores/build --to ./stores/s_driver  --pkg my-driver

# 3. 多 Store 编排运行（先按顺序拉起全部 service 并等待 ready，再执行前台 task）
gcpkg run \
  --ports ./my-plugins/ports --ports ./ports \
  --store ./stores/s_filter  my-filter \
  --store ./stores/s_decoder my-decoder \
  --store ./stores/s_driver  my-driver
```

### 4.3 常驻服务与跨机 Store 分发

- **常驻服务模式**：仅运行 `service` 端口时，使用 `--keep-alive`（持续运行直到收到中断信号）或 `--duration=SEC`（保持运行指定秒数后优雅关闭全部服务）：
  ```bash
  gcpkg run --keep-alive --ports ./my-plugins/ports \
    --store ./stores/s_filter my-filter \
    --store ./stores/s_decoder my-decoder
  ```
- **跨机 Store 统一架构**：`--store` 同样接受远程传输提供者支持的 URI（如 `ssh://user@host[:port]/remote/store`）。微内核 `runner.lua` 不硬编码 SSH，而是动态委托 `remote_transfer` 提供者（如 `core-ports/channels/ssh/provider.lua`）在远端主机上以统一语义拉起 `_run-one`，使本地多 Store 与跨机分布式流水线共享同一命令行与服务编排模型。
- **选项覆盖**：可通过 `-o PORT:KEY=VAL` 为任意节点指定监听地址、端口或业务参数（例如 `-o my-filter:host=0.0.0.0 -o my-filter:port=9000`）。
