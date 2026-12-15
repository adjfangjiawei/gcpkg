# 形式化验证、虚拟环境模拟与白名单执行安全（Formal Verification）

`gcpkg` 内置**通用零副作用形式化验证引擎（`--formal-test`）**与**全时生效的完整路径可执行白名单（`E_UNREGISTERED_EXECUTABLE`）**，能够在不执行任何真实安装、不启动任何真实子进程、不写入任何真实磁盘文件的前提下，对任意命令、插件与原子化 Port 进行全分支反事实环境推演与 10 类混沌故障注入测试。

---

## 1. 通用全局标志 `--formal-test`（适用于任意命令）

`--formal-test` 是微内核级**全局横切标志**（绝非独立子命令；若直接调用 `gcpkg formal-test` 会按未安装命令返回 `E_COMMAND_NOT_INSTALLED`），可置于命令前或命令后，作用于**任意内置或插件命令**：

```bash
PORTS="./plugins:./sys-ports:./ports"

# 1. 形式化安装单个插件或原子 Port 家族（覆盖全模式 + 全故障矩阵 + 强制校验 formal_install 钩子）
gcpkg install --formal-test \
  --ports "$PORTS" \
  --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty \
  --all-modes --require-formal-hook --fault-matrix \
  ports/llvm-project

# 2. 标志置于命令前同样有效，支持反事实目标环境 --if / --target 与多远端模拟 --sim-remote
gcpkg --formal-test install \
  --ports "$PORTS" \
  --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty \
  --if "os=linux,arch=x86_64,libc=musl,stdlib=libc++,@http=plugins/acquire/curl-http" \
  --discover-all --fault-matrix \
  --sim-remote "gpu-node:os=linux,arch=x86_64,libc=glibc,max_glibc=2.38,stdlib=libstdc++,max_glibcxx=3.4.32,nvidia_driver=550.54.14" \
  plugins/acquire/7zip-archive

# 3. 验证 allow_host_install=false 对 mutates_host 模式的 fail-closed 拦截（应报 E_HOST_MUTATION_FORBIDDEN）
gcpkg install --formal-test \
  --ports "$PORTS" \
  --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty \
  --target "os=linux,arch=x86_64,libc=glibc,stdlib=libstdc++,allow_host_install=false" \
  'ports/llvm-project[mode=apt-llvm]'

# 4. 适用于任意其他命令（run / uninstall / gc / verify / audit / check / graph 及任意插件命令）
gcpkg run       --formal-test --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty --ports "$PORTS" plugins/registry/http-server
gcpkg uninstall --formal-test --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty --ports "$PORTS" ports/curl
gcpkg gc        --formal-test --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty --fault-matrix
gcpkg verify    --formal-test --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty --fault-matrix
gcpkg audit     --formal-test --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty
gcpkg check     --formal-test --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty --ports "$PORTS"
gcpkg graph     --formal-test --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty --ports "$PORTS" ports/tar--gnu
```

---

## 2. OS 内核级硬隔离与 C++20 不可捕获熔断

进入 `--formal-test`（或 `GCPKG_FORMAL_MODE=1`）时，C++20 微内核立即安装**单向不可逆**防护屏障，从根本上杜绝任何 Port 或插件未做好形式化短路而穿透到真实宿主机：

| 防护层 | 实现机制 | 越权后果 |
| --- | --- | --- |
| **Linux 内核 Seccomp-BPF** | `prctl(PR_SET_NO_NEW_PRIVS, 1)` + `SECCOMP_MODE_FILTER`，拦截 `execve` / `execveat` / `fork` / `vfork` / 非线程 `clone`（`clone3` 回退 `ENOSYS`） | 内核直接发 `SIGSYS`（退出码 `159`）击杀进程 |
| **Windows 内核 JobObject** | 绑定 `JOB_OBJECT_LIMIT_ACTIVE_PROCESS = 1` 禁止派生任何子进程 | OS 内核拒绝创建子进程 |
| **C++20 进程/写盘/插件守卫** | `Process::{execute,spawnChannel,spawnBackground}`、`sys.write/mkdir/rm/copy/rename/symlink/chmod`、`sys.load_plugin` 入口硬拦截 | 打印 `FATAL [E_FORMAL_REAL_PROCESS_FORBIDDEN \| E_FORMAL_REAL_FS_WRITE_FORBIDDEN \| E_FORMAL_NATIVE_PLUGIN_FORBIDDEN]` 并调用 `std::abort()`（Lua `pcall` 绝不可捕获） |

---

## 3. 全时生效的单文件完整路径可执行白名单（`E_UNREGISTERED_EXECUTABLE`）

即使在**非 `--formal-test`** 的常规运行模式下，C++20 `Source/Core/Process.cpp` 也永久强制执行严格的单文件完整绝对路径白名单：

- **纯单文件白名单注册**：`registerAllowedExecutable(fullPath, source, owner)` 仅接受规范绝对文件路径，严格拒绝：
  - 裸命令名（如 `ls`）→ `E_EXEC_ALLOWLIST_REQUIRES_FULL_PATH`；
  - 通配符（如 `/usr/bin/*`）→ `E_EXEC_ALLOWLIST_WILDCARD_FORBIDDEN`；
  - 整目录授权（如 `/usr/bin`）→ `E_EXEC_ALLOWLIST_DIR_FORBIDDEN`（插件与系统 Port 严禁注册整个目录）。
- **全途径探查与硬崩溃**：`Process::{execute,spawnChannel,spawnBackground}` 在执行任何子进程前（涵盖 `sys.exec` / `capture` / `spawn_bg` / `spawn_channel` / `parallel_exec`、`exec.*`、裸名 `PATH` 解析及 `/usr/bin/env` 间接转发）均解析目标可执行文件的规范路径并记录审计轨迹；任何未注册命令一律打印 `FATAL [E_UNREGISTERED_EXECUTABLE]` 并 `std::abort()` 硬崩溃。
- 可随时通过 `gcpkg audit bins` / `gcpkg audit all` 查看当前全部已注册的完整路径白名单表。

---

## 4. 虚拟本地与多远端模拟器（`sim_env.lua`）与 `IntentLedger`

在 `--formal-test` 下，所有外部交互全部退化为**纯内存查表 + 结构化意图记录（`IntentLedger`）**，微内核本身严格保持红线 1 纯度（`lua/gcpkg/formal.lua` 零硬编码领域变量名、零硬编码 OS/Arch/libc 预置画像）：

- **完备虚拟子系统**：
  - `VirtualFS`：虚拟只读/可写目录树、文件权限、软链与路径边界模拟；
  - `VirtualRuntimeABI`：虚拟 C/C++ 运行库与标准库状态（`glibc`/`musl`/`ucrt`/`bionic`、`libstdc++` `GLIBCXX`/`CXXABI`/`CXX11_ABI`、`libc++`、`msvc-stl`）；
  - `VirtualHardware`：虚拟 GPU/驱动边界（如 NVIDIA/CUDA 驱动版本与 `runtime_contracts:` 契约校验）；
  - `VirtualPkgDB`：虚拟 OS 包数据库（模拟 `before`/`after` 差集、`rdepends` 与边界 79 核心保护）；
  - `VirtualStore`：虚拟两阶段原子提交、断电孤儿清理、租约锁与内容篡改检测；
  - `VirtualRemoteWorld`：虚拟多远端节点、传输链路状态与跨机 ABI 兼容性推演。
- **拓扑形式化安装与深度行为对抗验证**：
  - 按依赖 DAG 拓扑序依次执行每个节点的 `build.lua` `formal_install(ctx)`，并将所有外部意图写入 `ctx.intent`；
  - 回放真实 `use.lua` 的 `consume(ctx, env, manifest)` 与 `activate(ctx, env, manifest)`，检查零 `E_ENV_CONFLICT` 与零开发期环境变量泄漏（策略由已安装插件通过通用 `formal_env_policy` 提供）；
  - 实例化每个插件的真实 `plugin.lua` 并运行 `formal_verify(vctx)`，在虚拟环境中执行正向与对抗用例（路径穿越、软链逃逸、解压炸弹配额、损坏输入、缺失二进制、版本漂移与宿主机保护）；
  - 微内核边界强制拦截 `mutates_host == true` 且 `allow_host_install == false` → `E_HOST_MUTATION_FORBIDDEN`。

---

## 5. 常用参数与 10 类混沌故障矩阵

| 参数 | 作用 |
| --- | --- |
| `--env k=v,...` / `--if k=v,...` / `--target k=v,...` | 指定反事实本地/目标环境事实（含 `allow_host_install=false`、`offline=true`、`external_present=false` 等开关） |
| `--matrix k=v1,v2;...` | 展开多维反事实环境矩阵并输出差异报告 |
| `--preset <name>` | 加载由插件或 Store YAML 声明的命名环境矩阵 |
| `--sim-remote <name:k=v,...>` | 注入虚拟远端机器画像，验证跨机迁移、C++ 标准库漂移与 GPU 驱动契约 |
| `--all-modes` / `--all-features` / `--all-branches` / `--discover-all` | 自动枚举 `modes:`、`features:`、`when:` 事实值、外部开关与多候选 `@capability` 提供者 |
| `--require-formal-hook` | 强制要求闭包内所有节点实现真实 `formal_install(ctx)`，禁止静默降级 |
| `--fault <kind>` / `--fault-matrix` | 注入单类或全部 10 类混沌故障，校验精准 `E_*` fail-closed 与故障后 Store 一致性 |
| `--json` / `--fail-fast` | 输出结构化 JSON 报告 / 首错即停 |

### 10 类内置混沌故障（`--fault-matrix`）

`remote_crash`（远端中途宕机）、`power_loss`（两阶段提交断电）、`network_down`（断网）、`host_pkg_drifted`（宿主包版本/文件漂移）、`host_pkg_protected`（宿主包受反向依赖或核心保护）、`content_tamper`（产物摘要篡改）、`lease_held`（活跃运行租约占用）、`plugin_crash`（子进程插件崩溃）、`cpp_stdlib_drift`（跨机 C++ 标准库 ABI 漂移）、`gpu_driver_missing`（目标机缺失或低版本 GPU 驱动）。

---

## 6. 9 道提交前自动化验证门禁

任何修改 `Source/`、`lua/`、`plugins/`、`ports/`、`sys-ports/` 的变更均须通过全部 9 道门禁（详情见 [ENGINEERING_AUDIT_STANDARD.md](ENGINEERING_AUDIT_STANDARD.md)）：

```bash
python3 tests/test_host_isolation_audit.py
python3 tests/test_atomic_granularity_audit.py
python3 tests/test_port_acceptance_audit.py
python3 tests/test_negative_impact_gate.py
python3 tests/test_formal_no_exec_gate.py
python3 tests/formal_proofs/prove_all_boundaries.py
lua5.4 tests/test_microkernel_contracts.lua
lua5.4 tests/test_safety_and_audit.lua
gcpkg install --formal-test --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty --ports ./plugins:./sys-ports:./ports --require-formal-hook --fault-matrix <plugin-or-port>
```
