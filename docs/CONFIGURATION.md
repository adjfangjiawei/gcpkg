# 配置指南（Configuration）

本文介绍如何配置 Store 目录、端口搜索路径、配置文件字段、能力提供者（`@capability`）、顶层插件活跃版本锁定以及常用环境变量。

---

## 1. Store 路径配置与优先级

Store 保存下载缓存（`cache/`）、解压源码（`src/`）、构建中间产物（`build/`）、安装前缀（`pkg/`）、权威清单（`manifest/`）、运行租约（`.gcpkg/leases/`）以及配置文件（`.gcpkg/config.yaml`）。

### 管理默认 Store

```bash
# 设置默认 Store（写入引导配置 config.yaml）
gcpkg store set /path/to/gcpkg-store

# 查看当前生效的 Store 路径与来源
gcpkg store show

# 清除默认 Store 配置
gcpkg store unset
```

### 解析优先级（由高到低）

| 优先级 | 来源 | 说明 |
| --- | --- | --- |
| 1 | `--store <SPEC>` | 单次命令覆盖；支持本地路径或已安装 `@store:<scheme>` 远程 URI（如 `ssh://user@host/opt/store`、`adb://serial/data/local/tmp/store`） |
| 2 | `GCPKG_STORE` | 当前 shell 会话级 Store 路径 |
| 3 | `config.yaml` 中的 `store:` | 由 `gcpkg store set` 持久化的默认路径 |
| 4 | `<program_root>/store` | 未显式配置时的默认位置 |

> **Windows 盘符识别规则**：形如 `C:\store`、`F:/gcpkg-store` 的单字母盘符路径始终判定为本地 Store，不会与远程协议 URI（`scheme://...`）冲突。

### 配置文件位置

`gcpkg` 按以下顺序查找配置文件：
1. 环境变量 `GCPKG_CONFIG` 指定的精确文件路径；
2. 当前 Store 内的 `<store>/.gcpkg/config.yaml`；
3. 程序引导配置 `<program_root>/.gcpkg/config.yaml`（用于解析持久化 `store:` 路径）。

---

## 2. 配置文件结构与 `gcpkg config` 命令

配置文件采用标准 YAML 1.2（JSON 亦完全兼容）。微内核不对业务字段硬编码，所有插件按自身命名空间读写对应段：

```yaml
store: "/opt/gcpkg-store"

# 全局默认 @capability 提供者映射
providers:
  "@http": "plugins/acquire/curl-http"
  "@container:tar": "plugins/acquire/gnu-tar"
  "@c-driver": "plugins/toolchain/drivers/clang"

# 命名目标画像快捷别名（与 --target 配合使用）
profiles:
  linux-arm64-musl:
    os: linux
    arch: aarch64
    libc: musl
    stdlib: libc++
  android-arm64:
    os: android
    arch: aarch64
    libc: bionic
    stdlib: libc++
    api_level: 29

# 远程 HTTP Port 注册表 / 应用商城列表（需安装 @port-registry:http/https 插件如 plugins/registry/http）
registries:
  - name: "corp-apps"
    uri: "https://apps.example.com/v1"
    scope_prefixes:
      - "ports/corp-*"
    auth_secret: "CORP_REGISTRY_TOKEN"   # 从 GCPKG_SECRET_CORP_REGISTRY_TOKEN 读取，零明文落盘
  - name: "local-dev"
    uri: "http://127.0.0.1:8080/v1"      # 回环地址默认允许明文 HTTP

# 领域插件配置段（由对应已安装插件读取，如 plugins/acquire/proxy、plugins/toolchain/c-toolchain）
proxy:
  url: "http://127.0.0.1:7890"
  no_proxy: "localhost,127.0.0.1"
```

### 通过命令行读写配置

```bash
# 查看当前合并后的完整配置（JSON 输出）
gcpkg config show

# 读取指定段或单个配置项（gcpkg config get <section> [<key>]）
gcpkg config get providers
gcpkg config get proxy url

# 写入指定配置项（gcpkg config set <section> <key> <value> 或 gcpkg config set <key> <value>）
gcpkg config set proxy url http://127.0.0.1:7890
gcpkg config set store /opt/gcpkg-store

# 查看、设置或取消 @capability 默认提供者
gcpkg config provider
gcpkg config provider @http plugins/acquire/curl-http
gcpkg config provider @vcs:git my-plugins/libgit2-vcs
gcpkg config provider @http ""     # 取消覆盖，恢复默认提供者
```

> 复杂嵌套结构（如 `profiles:` 目标画像别名）推荐直接编辑 `<store>/.gcpkg/config.yaml`。

---

## 3. 多 `--ports` 端口根目录挂载

`gcpkg` 采用三个正交的标准根目录：`plugins/`、`sys-ports/`、`ports/`，并允许随时叠加项目私有或第三方端口目录。

### 传递方式

- **路径列表分隔（URI 感知）**：Linux/macOS 使用 `:`，Windows 使用 `;`；列表拆分器原生识别 `scheme://host:port/...`（含 IPv6 `[::1]:8080`），在 POSIX 下混合传入远程注册表 URI 与本地目录时不会误切 `http://` 中的冒号：
  ```bash
  gcpkg install --ports ./plugins:./sys-ports:./ports ports/zlib--madler
  gcpkg search my-app --ports http://127.0.0.1:8080/v1:./ports
  ```
- **重复传参**：
  ```bash
  gcpkg install --ports ./my-ports --ports ./plugins --ports ./sys-ports --ports ./ports my-app
  ```
- **环境变量**：设置 `GCPKG_PORTS=./plugins:./sys-ports:./ports`（Windows 下用 `;`）。

### 端口查找优先级（同名端口先命中者生效）

| 优先级 | 作用域 | 路径 / 来源 |
| --- | --- | --- |
| 1 | 项目私有端口 | `<project>/gcpkg-ports/<port-id>/` |
| 2 | 用户级端口 | `$GCPKG_HOME/ports/<port-id>/` |
| 3 | 命令行 / 环境指定 | `--ports`、`GCPKG_PORTS`（本地目录或远程注册表 URI，按顺序）或内置 `<share>/{plugins,sys-ports,ports}` |
| 4 | Store 配置远程注册表 | `<store>/.gcpkg/config.yaml` 中的 `registries:`（按配置顺序，需安装 `@port-registry:<scheme>`） |

---

## 4. 能力提供者（`@capability`）替换优先级

任何虚拟能力（如 `@http`、`@container:tar`、`@compress:zstd`、`@vcs:git`、`@c-driver`、`@os-pkg-mgr`）均可按以下 6 级优先级灵活替换（高优先级覆盖低优先级）：

1. **端口节点自身 `provider_overrides:`**（写在 `features.yaml` 的顶层或具体 `mode` 下，仅影响当前端口构建，不泄漏给下游）；
2. **自举破环作用域帧 `provider_stack`**（在从源码构建某能力提供者自身及其传递依赖子树时，自动临时切换至 Stage-0 提供者，防止自举环）；
3. **命令行 `--provider @cap=<port>`**（单次生效）；
4. **项目 `gcpkg.yaml` 中的 `providers:`**；
5. **Store 配置文件 `config.yaml` 中的 `providers:`**；
6. **能力默认提供者**（按 `default_provider: true` 与 `when:` 特征谓词静态匹配）。

示例：在不改动任何端口配方的前提下，全局切换为 GNU `tar` 与 `curl` CLI 获取源码：

```bash
gcpkg install --ports ./plugins:./sys-ports:./ports \
  --provider @http=plugins/acquire/curl-http \
  --provider @container:tar=plugins/acquire/gnu-tar \
  ports/zlib--madler
```

---

## 5. 顶层 CLI 与 Store 协议的活跃槽位锁定

同一 Store 允许某个插件的多个版本（例如 `plugins/workspace@1.0.0` 与 `plugins/workspace@2.0.0`）共存：
- **端口构建与运行期**：每个端口严格使用其 `manifest.build_deps` / `manifest.runtime_deps` 中锁定的精确 `manifest.key`，天然支持多版本并发共存。
- **顶层 CLI 命令与 `@store:<scheme>` 协议**：由 `<store>/.gcpkg/store-active.yaml` 明确指定每个 Store 级能力的唯一活跃 `manifest.key`（默认取最高语义版本）。

可通过 `gcpkg store use`（按版本自动匹配已安装槽位）或 `gcpkg store pin`（按精确 `manifest.key` 锁定）切换与回滚活跃版本：

```bash
# 查看当前 Store 中所有已安装的 key
gcpkg list

# 按版本快捷切换活跃插件版本
gcpkg store use plugins/workspace@1.0.0

# 将 plugins/workspace 顶层命令锁定到指定已安装 key
gcpkg store pin plugins/workspace plugins__workspace-1.0.0-a1b2c3d4e5f6

# 查看 Store 健康总览、引脚清单与双 Store 差异
gcpkg store status
gcpkg store pins
gcpkg store diff /path/to/storeA /path/to/storeB

# 写入/读取 Store 级默认安装模式与精确槽位引脚
gcpkg config mode ports/llvm-project external
gcpkg config pin ports/curl ports__curl-8.13.0-<hash>
```

---

## 6. 常用全局命令行选项

| 选项 | 说明 |
| --- | --- |
| `--store <SPEC>` | 指定目标 Store（本地路径或远程 URI） |
| `--control-store <DIR>` | 操作远程 Store 时指定本地控制端 Store（用于加载本地已安装的 `@store:<scheme>` 插件） |
| `--ports <PATHS>` | 挂载端口根目录（可重复传参或用 `:` / `;` 分隔） |
| `--mode <NAME>` | 指定安装模式（如 `source`、`binary`、`external`、`apt`、`dnf`、`brew`） |
| `--feature <SPEC>` / `-f <SPEC>` | 启用或禁用特性（支持 `name`、`port:name`、`!name`） |
| `--target <SPEC>` | 指定正交目标画像（如 `os=linux,arch=aarch64,libc=musl,stdlib=libc++`）或已定义的 profile 别名 |
| `--provider <@cap=port>` | 覆盖指定能力的提供者端口 |
| `--jobs <N>` / `-j <N>` | 并行任务数 |
| `--offline` | 离线模式，禁止网络下载（使用本地缓存或已安装依赖） |
| `--allow-host-install` | 显式授权执行会修改宿主 OS 的渠道命令（如 `apt-get install`、`dnf install`） |
| `--allow-network-build` | 允许 Cargo/Go/Python/npm 等构建系统在构建期联网拉取二级依赖 |
| `--allow-nonfree` | 显式放行标记 `nonfree: true` 的专有工具（如 `unrar`） |
| `--allow-insecure-registry` | 显式允许非回环地址使用明文 `http://` 远程 Port 注册表（默认仅允许 HTTPS 或回环地址） |
| `--cascade` / `--autoremove` / `--all` | `uninstall` 选项：级联卸载反向依赖方 / 回收孤儿依赖 / 卸载同名全部变体 |
| `--keep-src` / `--keep-logs` | `uninstall` 选项：卸载时保留 `src/<key>` 或 `logs/<key>.log` 便于排障 |
| `--purge-host` / `--purge-host-transitive` / `--strict-purge-host` | `uninstall` 选项：经五重安全门禁连带清理确由 `gcpkg` 新装的 OS 渠道宿主包（可含传递包，严格模式遇受保护包报错） |
| `--prune` / `--clean-build` / `--cache` / `--registry-cache` | `gc` 选项：清理未锁定的多版本槽位 / 构建目录 / 下载缓存 / 远程注册表物化缓存 |
| `--root <NAME>` / `--limit <N>` / `--installed` | `search` / `ports` 选项：按根目录过滤、限制返回条数、仅搜索当前 Store 已安装包 |
| `--formal-test` | **通用零副作用形式化验证标志**（适用于任意命令：`install`/`run`/`uninstall`/`gc`/`verify`/`audit`/`check`/`graph` 及插件命令），在内核 Seccomp-BPF / Win32 JobObject 与虚拟模拟器（`sim_env.lua`）下运行；配套 `--env`/`--if`/`--matrix`/`--preset`/`--all-modes`/`--all-features`/`--discover-all`/`--fault`/`--fault-matrix`/`--sim-remote`/`--require-formal-hook`（见 [FORMAL_VERIFICATION.md](FORMAL_VERIFICATION.md)） |
| `--safe` | 交互式安全守卫（`install`/`uninstall`/`run`）：执行前先做 Pre-Flight Safety Audit，运行期实时暂停并打印触碰宿主机系统的写入、执行与读取操作及 Lua 调用栈供 `[y]`/`[a]`/`[n]` 确认；非交互终端默认拒绝报 `E_SAFE_MODE_DENIED` |
| `--pin <port>=<key>` | Tier-0 精确产物引脚：直接绑定已安装的精确 `<output_key>`（放行前仍强制校验闭包、ABI、活体、版本与特性） |
| `--strict-versions` / `--frozen` | 严格限制仅使用 `features.yaml` 显式声明版本 / 启用 `gcpkg.lock` 分层零漂移前置校验 |
| `--force` | 强制重装或忽略反向依赖检查（`E_DEPENDED_BY`）；**铁律：`--force` 绝不跳过活跃运行租约保护（`E_PORT_IN_USE`）** |
| `--metadata` / `--content` / `--runtime` / `--development` / `--bindings` / `--full` | `verify` 分层校验级别（诚实区分元数据校验、全树内容摘要、运行/开发闭包与宿主绑定校验） |
| `--tree` / `--full` / `--files` / `--orphans` / `--broken` | 内省与审计选项（适用于 `info`/`list`/`artifacts`/`tree`/`files`） |
| `--dry-run` | 仅预览计划（含 `uninstall --purge-host` 三栏审计清单），不写入磁盘 |
| `--json` | 以严格结构化 JSON 输出到 `stdout`（诊断日志自动路由至 `stderr`，不污染 JSON） |
| `--verbose` / `-v` | 打印详细执行命令与调试信息 |

---

## 7. 环境变量一览

| 变量 | 说明 |
| --- | --- |
| `GCPKG_STORE` | 覆盖当前会话的目标 Store 路径 |
| `GCPKG_CONFIG` | 指定配置文件路径 |
| `GCPKG_HOME` | 用户级根目录（默认 `~/.gcpkg`，包含用户级端口 `$GCPKG_HOME/ports/`） |
| `GCPKG_PORTS` | 默认附加的端口根目录列表（POSIX 用 `:`，Windows 用 `;`） |
| `GCPKG_SHARE` | 覆盖内置 `lua/`、`include/PluginABI.h` 与默认根目录查找位置（默认按 `GCPKG_SHARE` → `<exeDir>/../share/gcpkg` → `<exeDir>/../..` → 编译期源目录 → 当前工作目录顺序查找 `lua/main.lua`） |
| `GCPKG_LUA_PATH` | 附加微内核 Lua 模块搜索路径 |
| `GCPKG_VERBOSE` | 设为 `1` 开启详细命令日志 |
| `GCPKG_PROXY` / `GCPKG_NO_PROXY` | 会话级代理配置（由 `plugins/acquire/proxy` 解析，见 [PROXY.md](PROXY.md)） |
| `GCPKG_FORMAL_MODE` | 设为 `1` 时启用 C++20 与内核级零副作用形式化防护（等价于 `--formal-test` 启动的内核屏障） |
| `GCPKG_LLVM_HOME` / `LLVM_HOME` | 指定宿主机 LLVM 根目录（供 `ports/llvm-project[mode=external]` 探测） |
| `GCPKG_SECRET_<NAME>` | 零泄漏密钥源，仅对在 `permissions.secrets` 中显式声明 `<NAME>` 的插件通过 `ctx.secret(name)` 可见，自动脱敏 |
