# 诊断与故障排查（Troubleshooting）

## 1. 常用诊断命令

```bash
# 微内核内置诊断、内省与形式化验证命令（空 Store 直接可用）
gcpkg --version
gcpkg _host-probe     # 输出当前宿主 OS/Arch/uname/page_size/plugin_abi 与已安装 ABI 轴探测 JSON
gcpkg store status
gcpkg list
gcpkg artifacts <PORT>
gcpkg info <PORT|KEY> --full
gcpkg tree <PORT|KEY> --files
gcpkg why <PORT|KEY>
gcpkg explain <PORT> --ports ./plugins:./sys-ports:./ports
gcpkg owns <PATTERN>
gcpkg logs <PORT|KEY> --tail 100
gcpkg audit all       # 打印 C++20 完整路径白名单、全部纳管目录、权限矩阵与安全评估
gcpkg verify --full
gcpkg check --ports ./plugins:./sys-ports:./ports
gcpkg graph <PORT> --ports ./plugins:./sys-ports:./ports
gcpkg install --formal-test --store /mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/formal-empty --ports ./plugins:./sys-ports:./ports --all-modes --fault-matrix <PORT>

# 插件诊断命令（安装对应插件后可用）
gcpkg doctor          # 需 plugins/toolchain/c-toolchain
gcpkg toolchain       # 需 plugins/toolchain/c-toolchain
gcpkg proxy --check   # 需 plugins/acquire/proxy
gcpkg migrate-info    # 需 plugins/migrate
```

所有构建与安装过程的完整命令输出均持久化在 `<store>/logs/` 下；命令附加 `--verbose` / `-v` 可实时打印完整子进程 `argv`。

---

## 2. 结构化错误码速查与处理方案

| 错误码 | 触发原因 | 解决方法 |
| --- | --- | --- |
| `E_COMMAND_NOT_INSTALLED` | 调用的领域子命令（如 `build`、`doctor`、`migrate`、`proxy`、`registry`）在当前 Store 中未安装对应插件 | 安装对应插件：`plugins/workspace`、`plugins/toolchain/c-toolchain`、`plugins/migrate`、`plugins/acquire/proxy` 或 `plugins/registry/http` |
| `E_PLUGIN_NOT_INSTALLED` | 所需插件未在目标 Store 中安装（例如 `--purge-host` 对应的 OS 渠道插件未安装） | 安装缺失插件后重试（宿主系统包保持原样不受影响） |
| `E_STORE_PROTOCOL_NOT_INSTALLED` | 使用了 `ssh://`/`ws://`/`adb://` 等远程 `--store`，但控制端 Store 未安装 `@store:<scheme>` 提供者 | 在控制端安装对应协议插件，如 `gcpkg install --ports ... 'plugins/store[ssh]'` |
| `E_REGISTRY_PROTOCOL_NOT_INSTALLED` | `--ports` 或 `registries:` 包含 `http://`/`https://` 等远程注册表 URI，但 Store 未安装 `@port-registry:<scheme>` 提供者 | 安装对应注册表客户端插件，如 `gcpkg install --ports ... plugins/registry/http` |
| `E_REGISTRY_INSECURE_HTTP` | 非回环远程 Port 注册表使用了明文 `http://` | 改用 `https://`，或在确认受控内网时配置 `allow_insecure_http: true` / 传 `--allow-insecure-registry` |
| `E_REGISTRY_HASH_MISMATCH` / `E_REGISTRY_PATH_TRAVERSAL` / `E_REGISTRY_SCOPE_VIOLATION` / `E_REGISTRY_VERSION_NOT_FOUND` | 远程注册表文件 SHA-256 校验失败、返回非法穿越路径、发布了超出 `scope_prefixes` 的受保护端口或请求版本不存在 | 校验服务端端口文件与 ETag，或检查 `config.yaml` 中 `registries[].scope_prefixes` 与版本号 |
| `E_BROKEN_PLUGIN_DEPENDENCY` | 已安装插件的 `runtime_dependencies` 闭包残缺（常见于被 `--force` 强卸了底层依赖） | 运行 `gcpkg verify` 查看具体缺失依赖并重新 `gcpkg install` 补齐 |
| `E_DEPENDED_BY` / `E_PORT_IN_USE` | 试图卸载仍被其他已安装包依赖，或正被活跃 `gcpkg run` 进程租约占用的端口 | `E_DEPENDED_BY` 可传 `--cascade` 级联卸载；`E_PORT_IN_USE` 必须先停止活跃运行服务（**`--force` 绝不绕过活跃租约**；死 PID 过期租约可由 `gcpkg gc` 清理） |
| `E_UNREGISTERED_EXECUTABLE` / `E_EXEC_ALLOWLIST_DIR_FORBIDDEN` / `E_EXEC_ALLOWLIST_REQUIRES_FULL_PATH` / `E_EXEC_ALLOWLIST_WILDCARD_FORBIDDEN` | 试图执行未在 C++20 单文件完整路径白名单中登记的命令（如裸 `ls` 或未注册 `/bin/ls`），或插件试图注册裸名/通配符/整目录（如 `/usr/bin`） | 这是不可捕获的致命拦截（`std::abort()`）：必须通过正规端口/渠道精确逐个注册单个可执行文件的完整绝对路径；运行 `gcpkg audit bins` 核查白名单 |
| `E_FORMAL_REAL_PROCESS_FORBIDDEN` / `E_FORMAL_REAL_FS_WRITE_FORBIDDEN` / `E_FORMAL_NATIVE_PLUGIN_FORBIDDEN` / `E_FORMAL_BEHAVIOR_FAILED` | 在 `--formal-test` 零副作用形式化验证期间，Port 或插件未做好形式化短路而试图启动真实进程/写入真实文件/`dlopen` 原生 `.so`，或深度行为对抗用例未通过 | 在对应 `build.lua` 中完善 `formal_install(ctx)` 使用 `ctx.sim` + `ctx.intent` 短路，或修复 `plugin.lua` 被 `formal_verify(vctx)` 捕获的真实行为缺陷 |
| `E_SAFE_MODE_DENIED` / `E_UNSAFE_OPERATION_BLOCKED` | `--safe` 模式下用户在交互审批中拒绝（或非交互终端默认拒绝）宿主机触达操作，或脚本试图删改系统核心目录 / 读取敏感凭据文件 / 未授权提权 | 审阅结构化 Trace 与 Lua 调用栈确认风险；移除越权宿主访问或改用 Store 隔离模式 |
| `E_ARTIFACT_CONTENT_CONFLICT` / `E_STAGING_PATH_LEAK` / `E_ENV_CONFLICT` | 同 `OutputKey` 出现不同内容摘要、构建产物残留 staging 绝对路径，或两个 `use.lua` 对同一 `exclusive` 环境变量写入冲突值 | 检查构建非确定性、改用 `ctx.logical_prefix` + 纯相对路径导出，或协调 `use.lua` 环境写入策略 |
| `E_HOST_PACKAGE_NOT_OWNED` / `E_HOST_PACKAGE_PROTECTED` | `--purge-host` 命中了宿主机原有引用包、跨 Store 共享包，或仍被宿主机其他系统包依赖 / 受核心保护的 OS 包 | 默认已安全保留在 `host_kept_safe` 中；先用 `--purge-host --dry-run` 查看具体保留原因 |
| `E_UNDECLARED_PLUGIN_DEPENDENCY` | 端口在 `build.lua` / `run.lua` 中调用了未在其 `features.yaml` 声明的插件、能力或原生 `.so` | 在该端口对应 `mode` 的 `build_dependencies` 或 `runtime_dependencies` 中补齐声明 |
| `E_CAPABILITY_NOT_INSTALLED` / `E_CAPABILITY_UNRESOLVED` | 所需的 `@capability` 无匹配提供者或存在歧义 | 挂载包含对应插件的 `--ports` 目录，或用 `--provider @cap=plugins/...` 显式绑定 |
| `E_HOST_TOOL_FORBIDDEN` | 试图调用未由任何已安装依赖提供的宿主机裸二进制（在 `clean_env` 隔离下被拦） | 将所需工具作为正规端口加入 `build_dependencies`（如 `ports/git--git`、`ports/posix-tools`） |
| `E_PORT_NOT_INSTALLED` / `E_PORT_NOT_EXECUTABLE` | 执行 `gcpkg run` 时目标可执行端口未安装在对应 Store，或已安装产物不包含 `share/gcpkg/run.lua` | 先对目标 Store 执行 `gcpkg install`（或 `gcpkg migrate --pkg <port>`），确认端口声明了 `executable: true` 并随包安装了 `share/gcpkg/run.lua` |
| `E_PLUGIN_ABI_MISMATCH` | 原生 `.so`/`.dylib`/`.dll` 插件的 `PluginABI` 主版本不匹配、次版本高于当前宿主，或 `lua_capi` 插件与宿主 `lua_version_num` 不一致 | 运行 `gcpkg _host-probe` 比对 `plugin_abi`，重编译该插件或改用与 `liblua` 解耦的 `gcpkg_vtable` / `gcpkg_rpc_v1` 模式 |
| `E_AMBIGUOUS_VERSION` | Store 中存在多个同 ABI 已安装版本且未指定精确版本或槽位 | 传入 `port@version`、配置 `gcpkg.lock`，或用 `gcpkg store pin` 锁定活跃槽位 |
| `E_DIAMOND_VERSION_CONFLICT` / `E_DIAMOND_FEATURE_CONFLICT` | 单个目标链接闭包内混入了同一库的冲突版本或互斥特性 | 在 `gcpkg.yaml` `options:` 中统一收敛版本或特性 |
| `E_MODE_MISSING_FEATURE` | 所选非源码模式（如 `mode=apt`）的 `provides_features` 不包含消费方请求的特性 | 切回 `mode=source` 或移除不被该渠道支持的特性 |
| `E_HOST_MUTATION_FORBIDDEN` | 渠道（如 `apt`/`dnf`）需执行修改宿主 OS 的安装命令，但未获显式授权 | 确认允许后加 `--allow-host-install`，或按错误提示手动安装宿主包后重跑（已安装时幂等只读，无需授权） |
| `E_PRIVILEGE_REQUIRED` | 修改宿主 OS 渠道命令缺少 root/sudo 权限 | 提权运行、授权 `sys-ports/sudo-cli`，或改用无需 root 的 `mode=binary` / `mode=source` |
| `E_CHANNEL_VERSION_MISMATCH` / `E_CHANNEL_TRIPLET_MISMATCH` | OS 渠道版本超出 `version_range`，或在交叉目标上误用了宿主 `scope=system` 渠道 | 对目标运行期依赖改用 `mode=source` 或匹配版本的 `mode=binary` |
| `E_NON_PORTABLE_SYSTEM_DEP` / `E_SYSTEM_PACKAGE_DRIFT` | 跨机迁移遇到非可移植的宿主渠道包，或宿主包在入库后被外部卸载/升级 | 使用 `--rebuild-portable` 切回源码/二进制模式，或重装刷新投影 |
| `E_COMPILER_STATIC_MIX` / `E_STDLIB_MISMATCH` | 同一链接闭包内混链了不同编译器产出的静态库或混用了 `libstdc++` 与 `libc++` | 统一目标画像的 `stdlib`；`gcc-only` 端口改用 `[shared]` 动态库隔离 |
| `E_PAGE_SIZE_MISMATCH` | ELF/Mach-O 段对齐 `p_align` 小于目标宿主机页大小（如 Apple Silicon 16K、Android 15 16K、ARM64/PPC64LE 64K） | 使用匹配目标页大小的画像重建，或传入 `-Wl,-z,max-page-size=16384` |
| `E_REMOTE_ABI_INCOMPATIBLE` / `E_REMOTE_GCPKG_ABI_MISMATCH` | 远端目标 Store 的运行产物、原生 `.so` 插件或待同步 `gcpkg` 本体与远端探测 ABI 不兼容 | 启用 `--build-where=remote`，或按远端目标画像交叉构建后重试 |
| `E_FEATURE_UNSAT` / `E_PLACEMENT_UNSAT` | 端口特性组合存在不可满足约束（互斥组/冲突），或分布式节点不满足放置谓词 | 运行 `gcpkg features <port>` 检查互斥组，或调整目标节点画像 |
| `E_SANDBOX_VIOLATION` / `E_PERMISSION_DENIED` / `E_SANDBOX_UNAVAILABLE` | 脚本越权访问沙箱外文件、非渠道插件申请 `fs_read: "*"`、申请非常规系统安装目录、`sandboxed_strict` 无法建立内核隔离屏障，或越权读取 `ctx.secret` | 在 `features.yaml` `permissions:` 中按最小权限仅声明常规系统安装目录，或安装目标 OS 沙箱插件 |
| `E_FORBIDDEN_HOST_DIR` / `E_OUTSIDE_STORE_ACCESS_FORBIDDEN` | 试图访问或申请永久封禁目录（`/tmp`、`/var/tmp`、`/root/.cache`），或未显式声明即访问 `--store` 之外的宿主目录 | 这是不可捕获的致命拦截（C++20 `std::abort()`）：所有非系统构建、缓存与临时文件必须收敛在 `--store` 内；确需访问系统目录须在 `features.yaml` `permissions:` 声明常规系统安装目录（启动时将打印 `[HOST-DIR-ACCESS]` 风险等级警告） |
| `E_LICENSE_POLICY_DENIED` | 试图安装标记 `nonfree: true` 的专有工具（如 `unrar`） | 显式传入 `--allow-nonfree`，或改用开源替代提供者 |
| `E_PORT_MISSING_BEHAVIOR_LUA` | `gcpkg check` 发现某端口只有 `features.yaml` 而缺少 `build.lua` 或 `use.lua`/`plugin.lua`/`run.lua` | 按 [EXTENDING.md](EXTENDING.md) 补齐主动行为 Lua 脚本 |
| `E_ATOMIC_PRUNE_FORBIDDEN` / `E_ATOMIC_MONOLITH_CONFIGURE` / `E_ATOMIC_VENDORED_THIRD_PARTY` / `E_ATOMIC_DUPLICATE_SUBPORT_SRC` / `E_ATOMIC_BLOATED_UNIT` | `gcpkg check --policy atomic` 检出原子子包违规：在 `post_install` 删邻居、调用上游根级大配置脚本、私藏 vendored 第三方库、多子包重复编译同一源文件或粗粒度臃肿单体 | 按 `ports/curl` 功能点尺度基于真实上游源码拆解、剥离第三方为顶级 Port 并使用定向 `extract_paths` + 轻量构建 |

---

## 3. 常见场景排查

### 找不到端口（`E_PORT_NOT_FOUND`）

确认 `--ports` 是否同时挂载了三个标准根目录：
```bash
gcpkg ports --ports ./plugins:./sys-ports:./ports
```
Windows 下请使用 `;` 分隔（`--ports .\plugins;.\sys-ports;.\ports`），或重复传多个 `--ports` 参数。

### 找不到宿主机 Clang（`E_EXTERNAL_TOOL_MISSING`）

`ports/llvm-project`（默认 `23.1.7`）默认以 `mode=external` 探测宿主机 Clang/LLD。如果本机未安装 Clang，有以下四种选择：
1. 设置环境变量指向本机 LLVM 安装目录：`export GCPKG_LLVM_HOME=/usr/lib/llvm-23`；
2. 零 root 直接拉取官方预编译二进制：`gcpkg install --ports ./plugins:./sys-ports:./ports --mode=binary ports/llvm-project`；
3. Debian/Ubuntu 上使用官方声明式 `apt-llvm`（`https://apt.llvm.org/`）：`gcpkg install --ports ./plugins:./sys-ports:./ports --mode=apt-llvm --allow-host-install ports/llvm-project`；
4. 使用发行版默认包管理器渠道：`gcpkg install --ports ./plugins:./sys-ports:./ports --mode=apt --allow-host-install ports/llvm-project`。

### 下载超时或代理不生效

1. 确认已安装代理插件：`gcpkg install --ports ./plugins:./sys-ports:./ports plugins/acquire/proxy`；
2. 运行 `gcpkg proxy` 与 `gcpkg proxy --check` 检查生效地址和端口可达性；
3. 排查时加 `--verbose`（凭据会自动脱敏为 `***`），并查看 `<store>/logs/` 中的详细错误。

### `clangd` 无法跳转依赖头文件或源码

1. 确认项目根目录存在 `compile_commands.json` 与 `.clangd`；
2. 运行 `gcpkg compdb <project>`（需安装 `plugins/toolchain/c-toolchain`）重建统一编译数据库；
3. 不要手动删除或移动 Store 内的 `src/` 源码目录。

### 移动 `gcpkg` 可执行文件后提示 `Lua engine not found`

`gcpkg` 按 `GCPKG_SHARE` → `<exeDir>/../share/gcpkg` → `<exeDir>/../..` → 编译期源目录 → 当前目录顺序查找 `lua/main.lua` 与 `include/PluginABI.h`。搬运二进制时请使用 `cmake --install build --prefix <dir>` 保持 `bin/gcpkg` 与 `share/gcpkg/` 相对布局，或显式设置 `export GCPKG_SHARE=/path/to/share/gcpkg`。

### 宿主机未安装 `lld` 时编译 `gcpkg` 本体

`CMakeLists.txt` 默认在 ELF 宿主机上以 `-DGCPKG_USE_LLD=ON` 自动探测 `ld.lld`。若宿主机无 `lld` 或需强制使用系统默认链接器，配置时传入 `-DGCPKG_USE_LLD=OFF` 即可。

### `gcpkg verify` 报告 Store 损坏或残留

运行 `gcpkg verify` 获取所有损坏 manifest 列表；对异常条目使用 `gcpkg install --force <port>` 重建，并用 `gcpkg gc --dry-run` / `gcpkg gc --clean-build --registry-cache` 清理残留 `.stage-*` 临时目录、过期死 PID 租约与未引用远程注册表物化缓存（活跃运行租约会自动受保护）。

### `gcpkg run` 多端口日志查看与输入焦点排障

- 每次 `gcpkg run` 默认在 `<control_store>/logs/run-<run_id>/`（或 `--log-dir`）生成 `<alias>.out.log`、`<alias>.err.log` 与按时间合并的 `combined.log`；
- 若某交互端口阻塞等待输入但按键无响应，在交互终端输入 `Ctrl+] l` 查看当前 `*` 焦点与 `[WAITING INPUT]` 徽标，再输入 `Ctrl+] f <alias>` 切换焦点；若在管道/CI 脚本中运行，使用 `--focus <alias>` 显式指定接收管道 `stdin` 的目标端口。
