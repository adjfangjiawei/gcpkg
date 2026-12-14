# 插件运行时与可执行 Port（`gcpkg run`）

除包与工作区管理外，`gcpkg` 还是一个通用的**微内核插件宿主与多 Store 服务编排运行时**：任意端口都可以编译原生动态库插件（`.so` / `.dylib` / `.dll`），或将自身声明为可执行端口（前台 `task` 或长驻后台 `service`），实现编译期/运行期依赖彻底分离、零重编译加载、跨 Store 调度与安全隔离运行。

---

## 1. 编译期、消费期与运行期依赖分离

在 `features.yaml` 中将构建期工具/头文件、开发消费依赖、运行期共享库以及延迟宿主硬件契约清晰分离：

```yaml
schema: 2
port: vp-cuda-filter--test
version: "1.0.0"
executable: true
run_mode: service
default_mode: source
modes:
  source:
    build_dependencies:
      - "ports/cuda-toolkit--nvidia"
      - "plugins/toolchain/c-toolchain"
    consume_dependencies: []
    runtime_dependencies:
      - "vp-transport--test"
      - "ports/cuda-toolkit--nvidia/cudart"
    runtime_contracts:
      - id: "@gpu-driver"
        requirements: { api: "cuda", min_driver: "550" }
features: {}
```

特性级别同样支持 `build_requires` 与 `runtime_requires`：

```yaml
features:
  cuvid:
    default: false
    description: "Enable NVIDIA NVDEC via gcpkg-managed headers"
    build_requires: ["ports/nv-codec-headers--ffmpeg"]
    runtime_requires: ["ports/ffmpeg/avutil[cuvid]"]
```

- **构建阶段**：`build_dependencies` 运行于构建宿主（`host_profile`），其头文件、工具与编译期插件仅在构建期可见；
- **运行阶段（`gcpkg run`）**：仅按 `runtime_dependencies` 闭包构建运行环境、调用各依赖的 `use.lua`、在 `execve` 之前注入动态库搜索路径；
- **跨机部署（`gcpkg migrate`）**：仅推送 `runtime_dependencies` 闭包，编译器、CMake、`nvcc`、TableGen 等留在构建机。

---

## 2. 原生动态库插件（`PluginABI.h`）

### 2.1 三种 ABI 模式

| ABI 模式 | 适用场景 | 特点 |
| --- | --- | --- |
| `gcpkg_vtable`（推荐） | C / C++ 扩展 Lua 函数 | 通过严格只追加（append-only）的 `major.minor` + `struct_size` 虚表（`gcpkg_plugin_api_t`）回调宿主，**不直接链接 `liblua`**，天然豁免 `lua_version_num` 绑定与跨机 `gcpkg` 可执行文件哈希差异 |
| `gcpkg_rpc_v1` | Rust / Go / Zig / C++ 工具与解析器 | 零 Lua 依赖的纯 C 二进制帧接口 `invoke(host, method, meta_json, payload, out_resp)`，支持可选 `<sym>_shutdown` 与 `<sym>_health` 钩子；同一实现无缝运行于 `in_process`、`subprocess` 或远端节点 |
| `lua_capi` | 直接使用 Lua 5.4 C API 的扩展 | 直接链接 `liblua5.4`，加载前严格校验 `lua_version_num` |

`PluginABI.h` 随 `gcpkg` 安装在 `<share>/include/PluginABI.h`（开发源树中位于 `<share>/Source/Core/PluginABI.h`），微内核 `plugins.runtime()`（及传递给 `native_plugin_builder` 的 `plugin_abi` 表）自动解析并返回：
- `abi_major` / `abi_minor`（当前 **`1.2`**，严格只追加 `host_ctx` 字段向后兼容 v1.0/v1.1 `.so`）、`struct_size`、`lua_version_num`、`lua_release`、`ext`（`.so` / `.dylib` / `.dll`）、`plugin_include_dir`、`lua_include_dirs`。

#### `gcpkg_vtable` C 插件最小范本

```c
#include "PluginABI.h"

static const gcpkg_plugin_api_t* g_api = NULL;

static int fn_add(gcpkg_lua_state* L) {
    int64_t a = g_api->checkinteger(L, 1);
    int64_t b = g_api->checkinteger(L, 2);
    if (g_api->abi_minor >= 1 && g_api->is_interrupted()) {
        return g_api->raise_error(L, "interrupted");
    }
    g_api->pushinteger(L, a + b);
    return 1;
}

int gcpkg_open_my_codec(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L) {
    if (!api || api->abi_version != GCPKG_PLUGIN_ABI_MAJOR) return 0;
    g_api = api;
    api->createtable(L, 0, 1);
    api->pushcclosure(L, fn_add, 0);
    api->setfield(L, -2, "add");
    return 1;
}
```

#### `gcpkg_rpc_v1` 语言无关插件最小范本（支持可选 `<symbol>_health` / `<symbol>_shutdown`）

```c
#include "PluginABI.h"
#include <string.h>

int my_rpc_entry(const gcpkg_rpc_host_t* host,
                 const char* method,
                 gcpkg_rpc_buf_t meta_json,
                 gcpkg_rpc_buf_t payload,
                 gcpkg_rpc_response_t* out) {
    (void)meta_json;
    if (strcmp(method, "echo") == 0) {
        char* buf = (char*)host->alloc(payload.len);
        if (buf && payload.len > 0) memcpy(buf, payload.data, payload.len);
        out->status = 0;
        out->payload = buf;
        out->payload_len = payload.len;
        return 0;
    }
    out->status = 1;
    return 1;
}

int my_rpc_entry_health(void) { return 0; }      /* 可选：0 表示健康 */
void my_rpc_entry_shutdown(void) { /* 可选清理 */ }
```

### 2.2 统一 Installed-Only 生命周期（`plugins.compile` + `ctx.plugin`）

所有原生动态库插件（无论是运行期还是构建期使用）均遵循**未安装绝不加载**铁律（已彻底移除绕过 DAG 的即席 `build_and_load`）：
- 在 `install` 阶段通过 `plugins.compile` 按对应 `target_profile` / `host_profile` 编译 `.so`/`.dylib`/`.dll`，写入相对前缀的 `rel_path` 与纯 `$ORIGIN` / `@loader_path` RPATH，完成纯 Lua 二进制静态审计并提交至不可变槽位（**绝不在构建机盲目 `dlopen` 目标平台 `.so`**，天然支持无 GPU 构建机与跨架构交叉编译）；
- 消费方在 `build.lua` / `plugin.lua` / `run.lua` 中仅能通过 `ctx.plugin(idOrAlias)` 加载自身或当前 `VisibilityClosure` 内已提交槽位，加载前强制执行 `ImmutableOutputRef` 摘要校验与全轴 `abi.compare_host` 门禁。

```lua
-- build.lua：编译运行期原生 .so 插件（不在构建机 dlopen）
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local prof = tc.target_profile(ctx.target_facts)
        local libDir = util.join(ctx.prefix, "lib", "gcpkg-plugins")
        ctx.fs.mkdirs(libDir)

        local relPath = "lib/gcpkg-plugins/libmy_codec" .. (prof.shared_ext or ".so")
        local outSo = util.join(ctx.prefix, relPath)

        tc.compile_shared_plugin({
            name = "my_codec",
            lang = "c",
            sources = { util.join(ctx.port_dir, "src", "my_codec.c") },
            includes = ctx.includes or {},
            rpaths = { "$ORIGIN", "$ORIGIN/.." },
            output = outSo,
            log = ctx.log,
        })

        return {
            libdirs = { libDir },
            native_plugin = {
                name = "my_codec",
                rel_path = relPath,                 -- 相对 prefix 路径，跨 Store 零改写可重定位
                symbol = "gcpkg_open_my_codec",     -- 导出入口符号名（C 函数名）
                abi_mode = "gcpkg_vtable",          -- gcpkg_vtable | gcpkg_rpc_v1 | lua_capi
                abi_major = 1,
                abi_minor = 2,
                isolation = "subprocess",           -- in_process | subprocess | sandboxed | sandboxed_strict
                thread_safe = true,                 -- 是否允许在多 VM Worker 并行加载
            },
        }
    end,
}
```

### 2.3 四档隔离模式与安全约束

在 `features.yaml` 的 `permissions:` 或 `native_plugin` 描述中指定 `isolation`（隔离策略按强下界合并，若无法建立所需 OS 隔离屏障则硬报 `E_SANDBOX_UNAVAILABLE`）：
- **`in_process`**：经审计的轻量高频纯计算插件，以 `dlopen(RTLD_NOW | RTLD_LOCAL)` 加载（同进程多版本无全局 C 符号串扰）；
- **`subprocess`**（解析器、浏览器、PDF、编辑器与第三方插件默认模式）：在独立 `gcpkg _plugin-host` 子进程中加载 `.so` 并通过二进制安全 Base64/RPC 帧通信；插件 `SIGSEGV` 崩溃仅隔离终止该 worker，绝不拉崩主进程；
- **`sandboxed`**：在 `subprocess` 之外叠加 OS 沙箱插件（`plugins/sandbox/*`）及 C++ 进程资源限额（`memory_mb`、`cpu_seconds`、`max_fds`、`max_pids`，底层对应 POSIX `setrlimit` / Win32 JobObject）；
- **`sandboxed_strict`**：强制要求内核级强沙箱就位（不可用时拒绝降级并报 `E_SANDBOX_UNAVAILABLE`）且控制帧使用独立受控 `extra_channels` 控制管道 FD。

> **作用域与多版本隔离**：Store 插件索引以精确 `OutputKey`（`by_key[outputKey]`）为键，彻底支持同一原生插件的多版本、多特性、多 ABI 共存；`ctx.plugin(portId)` 只能加载本端口自身或本端口 `VisibilityClosure` 中精确锁定的 `ImmutableOutputRef`，未声明依赖直接报 `E_UNDECLARED_PLUGIN_DEPENDENCY`。在 `--formal-test` 下任何真实 `dlopen` 均被 C++20 `E_FORMAL_NATIVE_PLUGIN_FORBIDDEN` 硬拦截。

---

## 3. 可执行 Port 与 Store 自包含 `gcpkg run`

### 3.1 声明与 `run.lua`

在 `features.yaml` 中声明 `executable: true`、`run_mode: service | task` 以及可选的 `stdin_mode: none | line | interactive | pty`（`service` 默认 `none`，独立 `task` 默认 `line`）：

```yaml
schema: 2
port: my-echo-server
version: "1.0.0"
executable: true
run_mode: service
stdin_mode: none
default_mode: source
modes:
  source:
    build_dependencies: ["plugins/toolchain/c-toolchain"]
    runtime_dependencies: ["plugins/os/linux"]
features: {}
```

安装时，`gcpkg install` 会把 `run.lua`（以及各运行期依赖的 `use.lua`）不可变落盘到 `<store>/pkg/<key>/share/gcpkg/`。运行阶段 **`gcpkg run` 100% 从 Store 自包含执行，完全无需 `--ports` 源码目录**。

`run.lua` 示例：

```lua
return {
    run = function(ctx)
        local host = ctx.option("host", "127.0.0.1")
        local port = tonumber(ctx.option("port", "9001"))
        local codec = ctx.plugin("my-echo-server")

        -- service 模式向编排器发布就绪信息（下游可通过 ctx.peer("srv1") / ctx.peers_of("my-echo-server") 发现）
        ctx.ready({ service = "my-echo-server", host = host, port = port })

        while not ctx.should_stop() do
            codec.poll_once(50)
            ctx.sleep_ms(10)
        end
        return 0
    end,
}
```

`run(ctx)` 上下文可用接口：

| 接口 | 说明 |
| --- | --- |
| `ctx.plugin(portId)` | 校验全部已注册 ABI 轴后零重编译加载自身或已声明 `runtime_dependencies` 的原生插件（省略参数默认加载自身） |
| `ctx.option(key, default)` | 读取实例级 `-o key=val` / `--opt key=val` 选项、manifest 默认选项或 `default` |
| `ctx.args` | 传入 `--` 后的附加命令行参数数组 |
| `ctx.ready(infoTable)` | `service` 模式向编排器广播就绪端点（发送带随机 nonce 的 `GCPKG_CTRL_V1 <nonce> READY <json>`，向后兼容 `GCPKG_READY_JSON`） |
| `ctx.wait_input(opts)` / `ctx.input_done()` | 显式声明端口正等待用户输入（`{ prompt = "...", kind = "line" \| "secret" \| "raw", timeout_ms = ... }`），发送 `GCPKG_CTRL_V1 <nonce> INPUT_WAIT` / `INPUT_DONE` 触发协调器焦点提示或自动切换 |
| `ctx.read_input_line(opts)` | 封装 `wait_input` → 阻塞读取一行 `stdin`（支持 `timeout_ms` 与跨调用行缓冲）→ `input_done` 的便捷原语；当 `kind = "secret"` 时输入内容绝不写入任何日志文件 |
| `ctx.stdout_write(s)` / `ctx.stderr_write(s)` | 无缓冲直写标准输出/标准错误（供协调器实时捕获与分流） |
| `ctx.peer(aliasOrName)` | 按 `--as` 实例别名或端口名读取上游已就绪 `service` 端点表 |
| `ctx.peers_of(portName)` | 当同一服务启动多个实例时，返回全部同名实例的端点列表 |
| `ctx.dep(idOrCap)` / `ctx.deps()` / `ctx.use(idOrCap)` / `ctx.use_all(cap)` | 访问运行期依赖闭包内已安装 manifest 与插件 API |
| `ctx.service(cat, name)` / `ctx.select_service(cat, opts)` | 检索当前运行期依赖作用域内注册的服务 |
| `ctx.should_stop()` | 轮询原子 `SIGINT`/`SIGTERM` 停机标志（C 插件亦可调用 `api->is_interrupted()`），实现优雅停机与资源释放 |
| `ctx.sleep_ms(ms)` / `ctx.now_ms()` | 毫秒级休眠与单调时钟时间戳 |
| `ctx.instance_dir` | 本次运行实例专属临时工作目录（位于 `<store>/instances/<instance_id>/`，退出自动清理） |
| `ctx.exec` / `ctx.capture` | 严格受限于 `runtime_deps` 的 `clean_env` 同步执行接口（支持 `limits = { memory_mb, cpu_seconds, max_fds, max_pids }`） |
| `ctx.spawn_channel` / `ctx.channel_read` / `ctx.channel_write` / `ctx.channel_close` / `ctx.poll_channels` / `ctx.poll_pid` / `ctx.stop_pid` | 非阻塞双向字节流管道与子进程组管理原语 |
| `ctx.secret(name)` | 读取在 `permissions.secrets` 中声明的零泄漏密钥，日志输出自动脱敏 |

### 3.2 多 Store 编排、实例别名与优雅停机

`gcpkg run` 严格执行**先安装后运行**（缺失端口报 `E_PORT_NOT_INSTALLED`，缺少 `share/gcpkg/run.lua` 报 `E_PORT_NOT_EXECUTABLE`，运行期依赖残缺报 `E_BROKEN_PLUGIN_DEPENDENCY`）。

```bash
# 1. 多 Store 编排：先按序拉起所有 service 等待 GCPKG_READY_JSON 就绪，再运行前台 task（全程零 --ports！）
gcpkg run \
  --store ./stores/s_filter  vp-cuda-filter--test -o port=9101 \
  --store ./stores/s_decoder vp-decode--test      -o port=9102 \
  --store ./stores/s_driver  vp-driver--test      -o input=./clip.mp4 -- --verbose

# 2. 同名服务多实例路由（局部 -o/--opt 选项归属当前任务不串扰 + --as 实例别名；仅启动 service 时自动常驻至 Ctrl+C）
gcpkg run \
  --store ./stores/s1 my-echo-server --as node-a -o port=9001 \
  --store ./stores/s2 my-echo-server --as node-b -o port=9002

# 3. 跨机运行（控制端已安装 plugins/store[ssh] 时无缝委派远端 Store 的 run_group）
gcpkg run \
  --store ssh://gpu-node/opt/store vp-cuda-filter--test --as gpu-filter -o host=10.0.0.12 -o port=9101 \
  --store ./stores/local-client    vp-driver--test
```

### 3.3 多 Port（本地 + 远端）连续日志捕获与交互式输入焦点切换

当运行多个端口、包含任意远端 Store 端口、或开启日志落盘（默认开启）时，`gcpkg run` 自动进入**统一多路事件循环**：

1. **全生命周期连续排空（杜绝 64KB 管道死锁）**：
   - 本地与远端所有 `service` 和 `task` 的 `stdout` 与 `stderr` 全程被协调器持续非阻塞排空并按 tick 批量落盘（单个高频刷屏服务受公平读限额约束，不会饿死焦点任务或控制帧）；
   - 控制帧采用每轮随机生成的 `GCPKG_CTRL_NONCE`（`GCPKG_CTRL_V1 <nonce> READY|INPUT_WAIT|INPUT_DONE <json>`），自动从日志输出与日志文件中剥离，杜绝业务输出误触发；
   - 终端实时打印带源标签前缀的输出（本地 `[<alias>]` / `[<alias>|err]`，远端 `[<host>:<alias>]`），同时持久化至 `<control_store>/logs/run-<run_id>/<alias>.out.log`、`<alias>.err.log` 与 `combined.log`（支持 `--log-max-mb <N>` 自动 `.log -> .log.1` 轮转，所有输出均经 `sandbox.redact_secrets` 脱敏）。
2. **单一所有者输入焦点路由（本地与远端一致）**：
   - 任何时刻至多 **1 个端口** 持有宿主机 `stdin` 焦点，杜绝多进程争抢键盘或触发 `SIGTTIN`；`stdin_mode: none` 的端口启动后立即关闭写入端送达干净 EOF；
   - 出站输入经每个端口有界（1 MiB）非阻塞 `stdin_write_queue` 写入，单个慢速或卡死远端进程不会阻塞其他服务的日志排空；
   - 初始焦点优先级：`--focus <alias>` > 唯一可输入 `task` > 首个 `stdin_mode ~= "none"` 的端口 > 无焦点；
   - 当非焦点端口（含远端端口）调用 `ctx.wait_input(...)` / `ctx.read_input_line(...)` 时：若当前无焦点且开启 `--auto-focus`（默认开启）则自动切焦；否则进入 `input_wait_queue` 并在终端高亮提示 `[gcpkg:input] '<alias>' is waiting for input — enter Ctrl+] f <alias> to switch focus`；持有焦点的端口退出时自动把焦点交接给队列中下一个存活的等待端口；
   - 当 `kind = "secret"` 时，输入字节仅透传至目标端口，**绝不写入任何 `run-<run_id>/*.log` 文件**。
3. **交互终端 `Ctrl+]` 焦点控制 vs 非交互管道直通**：
   - 在交互终端（`stdin_isatty() == true`）下，输入转义前缀（默认 `Ctrl+]`，标准行缓冲终端输入 `Ctrl+] <cmd><Enter>` 即可生效）：
     - `Ctrl+] l`：列出所有本地/远端运行端口状态、`*` 当前焦点与 `[WAITING INPUT]` 徽标；
     - `Ctrl+] f <alias>` / `Ctrl+] 1..9` / `Ctrl+] Tab`：实时将输入焦点切换至目标本地或远端端口；
     - `Ctrl+] b`：释放焦点进入纯日志观察模式；
     - `Ctrl+] e`：向当前焦点端口发送 `stdin` EOF；
     - `Ctrl+] m [alias]`：静音/取消静音指定端口的终端输出（不影响文件日志完整记录）；
     - `Ctrl+] q`：优雅停止所有本地与远端进程组；
   - 在非交互管道/CI 环境（`stdin_isatty() == false`，如 `printf "token\n" | gcpkg run ...`）下自动关闭转义拦截，宿主机 `stdin` 字节流原样透传给焦点端口并在 EOF 时准确关闭目标 `stdin`。

#### `gcpkg run` 日志与焦点控制选项

| 选项 | 说明 |
| --- | --- |
| `--focus <alias>` | 指定初始持有 `stdin` 焦点的端口别名 |
| `--auto-focus` / `--no-auto-focus` | 无焦点时是否允许首个 `INPUT_WAIT` 端口自动接管焦点（默认 `--auto-focus`） |
| `--log-prefix=auto\|always\|never` | 控制终端输出是否带 `[alias]` / `[host:alias]` 前缀（默认 `auto`：多端口或含远端时自动开启） |
| `--log-dir <DIR>` | 指定本次运行日志落盘目录（默认 `<control_store>/logs/run-<run_id>/`） |
| `--no-log-files` | 禁用文件日志落盘 |
| `--log-max-mb <N>` | 单日志文件轮转上限（MB，默认 `64`） |
| `--escape=<key>` / `--no-escape` | 自定义交互转义前缀（如 `ctrl+]`, `^a`）或关闭转义拦截 |
| `--direct-stdio` | 仅在单本地端口同时搭配 `--no-log-files --no-escape` 时启用进程内直接继承终端 stdio |

### 3.4 进程组回收与带存活校验的运行租约保护

- 所有启动的子进程均运行于独立进程组（POSIX `setpgid` + Linux `PR_SET_PDEATHSIG` / Win32 JobObject），`Ctrl+C` 或任一后台服务异常退出时自动回收整棵进程树；
- `gcpkg run` 运行期间会在 `<store>/.gcpkg/leases/<instance_id>.json` 写入活跃租约（记录 `pid`、`keys`、`started_at`），并在 `<store>/instances/<instance_id>/` 分配隔离实例目录；
- `gcpkg uninstall` 与 `gcpkg gc` 通过线性化租约状态机（`COMMITTED → RETIRED → 物理回收`）与 OS 级 PID 存活检测（`sys.pid_alive`）精准区分活跃租约（触发 `E_PORT_IN_USE` 保护，**`--force` 亦绝不绕过活跃租约**）与进程异常崩溃遗留的过期租约（由 `gcpkg gc` 自动清理）；且常规卸载/GC 绝不删除稳定 `.lock` 文件。
- 实机运行前可通过 **`gcpkg run --formal-test <port>`** 在零真实进程、零真实写盘下校验 `run` 命令与运行期依赖闭包。
