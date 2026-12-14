# 空 Store 自举、包级隔离投影与跨机迁移（Bootstrap & Migration）

本文说明 `gcpkg` 在一台空白机器上如何从零完成无环自举、如何通过包级隔离投影安全接入宿主机工具或 OS 包管理器，以及如何进行本地重定位与跨机 Store 迁移。

---

## 1. 最小宿主机依赖

- **运行 `gcpkg` 微内核**：仅需操作系统基础 C/C++ 运行库与 `liblua5.4`、`libyaml-cpp`；二进制本身不链接 `libcurl`、`libarchive`、`OpenSSL`。
- **源码编译 `gcpkg`**：C++20 编译器、CMake >= 3.28、Ninja/Make、`pkg-config`、`lua5.4`、`yaml-cpp`。
- **构建应用级 C/C++ 库**：空 Store 初始有 0 个活跃插件，通过下述四条无环冷启动路径之一自动完成自举，无需宿主机预装 `cmake`、`ninja`、`meson`、`pkgconf`、`patchelf` 等构建生态。

---

## 2. 空 Store 四条无环冷启动路径

根据目标机器是否具备宿主机编译器、root 权限与网络连接，可按需任选其一：

| 冷启动路径 | 适用环境 | 自举链路 |
| --- | --- | --- |
| **路径 A：已有宿主编译器** | 常规开发机 / WSL（无 root 也可） | `binfmt/elf` → `os/linux` → `channels/external` → `ports/llvm-project[mode=external]` → `c-toolchain[bootstrap]` → `ports/pkgconf` → 完整源码生态 |
| **路径 B：零编译器 + 有 OS 包管理器** | 干净 Linux 发行版容器（已授权 `--allow-host-install`） | `os/linux` → `channels/external` → `sys-ports/apt-cli` → `plugins/channels/apt` → `ports/llvm-project[mode=apt]` → 完整源码生态 |
| **路径 C：零编译器 + 无 root + 有网络** | 受限非 root 服务器 / CI Runner | `os/linux` + `acquire/{libcurl,libarchive,sha256-core}`（预置 Seed 包或 `external` `curl-http`/`gnu-tar`）→ `ports/llvm-project[mode=binary]` + `ports/cmake--kitware[mode=binary]` → 完整源码生态 |
| **路径 D：完全离线环境** | 内网隔离机 / 气隙环境 | 使用预填充的 `<store>/cache/` 或已迁移的离线 Store，配合 `--offline` 100% 离线复现 |

### 传递自举破环（`provider_stack`）

当用户全局切换底层能力提供者（例如 `--provider @http=plugins/acquire/curl-http --provider @container:tar=plugins/acquire/gnu-tar`），而恰好需要从源码编译 `ports/curl` 或 `ports/tar--gnu` 自身时，若其传递依赖（如 `ports/openssl`、`ports/zlib--madler`）也去解析同一个提供者就会形成环。

`lua/gcpkg/graph.lua` 在展开某能力提供者自身的传递子树期间，自动向 DFS 栈压入一个临时作用域帧 `provider_stack[@cap] = stage0_fallback`（例如 Seed 插件或 `mode=external` 工具），整棵构建子树无环通过并由内容摘要锁定共享缓存；出栈后自动恢复全局 `--provider`。

---

## 3. 零宿主穿透与包级隔离投影

### 3.1 `mode=external`（只读绑定宿主机工具，零修改宿主机）

`plugins/channels/external` **绝不**将 `/usr/bin`、`/bin`、`/usr/include` 或 `/usr/lib` 写入任何 manifest：
- 仅为端口显式声明的二进制（如 `ports/openssh--openssh` 的 `ssh`/`scp`/`sftp`）在 `<store>/pkg/<key>/bin/` 下生成薄包装器（`exec '/abs/path' "$@"`，Windows 生成 `.cmd`），保留多调用符号链接叶名（如 `clang++`、`ld.lld`），同时在 `manifest.bin_map` 中记录精确路径；
- 执行构建与运行命令时 `clean_env = true`，子进程 `PATH` 严格限定为当前端口已安装依赖闭包的 `binaries` 目录，宿主机上其他未声明工具（如裸 `git`、`gcc`、`python`）完全不可见。

### 3.2 OS 包管理器渠道（`apt` / `dnf` / `pacman` / `apk` / `brew` / `winget` / `pkg`）

所有 OS 包管理器渠道严格遵守以下四项安全与隔离规则：
1. **显式 CLI 依赖**：`plugins/channels/apt` 显式依赖 `sys-ports/apt-cli`（仅投影 `apt-get` 与 `dpkg-query`），`dnf`/`pacman`/`brew` 同理；
2. **先查后装（幂等只读优先）**：先用只读数据库命令（`dpkg-query -W` / `rpm -q` / `pacman -Q`）检查目标包是否已在宿主机就位；若已安装，则**零修改宿主、零 root 权限、100% 离线可用**；
3. **宿主修改授权门禁**：仅当目标包未安装且需要执行 `mutates_host: true` 命令时，要求用户显式传入 `--allow-host-install`（否则报 `E_HOST_MUTATION_FORBIDDEN` 并给出精确手动安装命令）；
4. **包级隔离投影（Package-Scoped Shadow Projection）**：通过 `dpkg-query -L` / `rpm -ql` / `pacman -Ql` 获取该包独占文件清单（跟随 `-dev` `.so` 软链到真实 runtime SONAME 目标），仅将该包自己的头文件、库与改写为 `prefix=${pcfiledir}/../..` 的 `.pc` 投影进 `<store>/pkg/<key>/{include,lib,bin}`，并做真实版本校验（`E_CHANNEL_VERSION_MISMATCH`）与存活漂移探针（`E_SYSTEM_PACKAGE_DRIFT`）。

| 平台 | 支持的渠道插件 |
| --- | --- |
| **Linux** | `plugins/channels/{apt,dnf,pacman,apk,zypper,nix,brew}` |
| **macOS** | `plugins/channels/{brew,macports,nix}` |
| **Windows** | `plugins/channels/{winget,scoop,choco,pacman}` |
| **FreeBSD** | `plugins/channels/{pkg,nix}` |

### 3.3 系统库与 OS 渠道包的安全卸载防误删（五重安全门禁）

宿主机上的包存在 4 类归属状态：`gcpkg_owned`（纯 Store 产物）、`referenced`（`mode=external` 或安装前宿主机已存在/仅被升级的包）、`installed_by_gcpkg`（安装前不存在、确由本次 `gcpkg install --allow-host-install` 新装）、以及 `partial`（部分原有引用 + 部分新装或拉入新传递依赖）。OS 渠道插件在宿主级渠道锁（`$GCPKG_HOME/locks/host-channel-<mgr>.lock`）保护下记录安装前/后已安装包集合差集至 `manifest.host_provenance`（并支持 `--force` 重装时保留历史来源、绝不将原有包误升级为 `installed_by_gcpkg`）。

卸载时严格执行五道安全门禁：
1. **默认 Store-only + 符号链接安全拆除**：`gcpkg uninstall <port>` 默认**仅删除 `$GCPKG_STORE` 内部的投影软链、薄包装器与元数据**（校验父目录真实路径而非跟随末端软链），绝不碰宿主机任何文件或包；
2. **显式授权 + 来源白名单**：仅当显式传入 `--purge-host` 时才检查 `host_provenance.installed_packages`（附加 `--purge-host-transitive` 才考虑 `transitive_installed`）；凡 `referenced`、`external` 或缺失 `host_provenance` 的旧 manifest 一律保守保留；
3. **当前 Store + 同机跨 Store 引用计数**：扫描当前 Store 全部剩余 manifest 以及 `$GCPKG_HOME/host-pkg-refs.json` 跨 Store 账本，仍被任何有效 manifest 引用的宿主包自动保留；
4. **OS 级反向依赖与系统核心保护**：由已安装渠道插件的 `uninstall_host_pkgs` 执行宿主机反向依赖检查（如 `apt-cache rdepends --installed`、`rpm -q --whatrequires`、`pacman -Qi`、`apk info -r` [注：`-r` 为反向依赖 required-by，切勿与正向依赖 `-R` 混淆]、`pkg info -r`、`brew uses --installed`）与受保护核心拦截（`Essential: yes`、`Priority: required|important`、`/etc/dnf/protected.d/*`、`vital == 1`）；删除前必须先经包管理器 dry-run 确认拟删集合 ⊆ 已批准集合并二次校验 OS 包库指纹连续性，其他不可访问 Store 挂载点保守视为 `KEEP`（不可证明即保留）；渠道插件未安装时报 `E_PLUGIN_NOT_INSTALLED`，命中保护时保留或于 `--strict-purge-host` 下报 `E_HOST_PACKAGE_PROTECTED`；
5. **`--dry-run` 三栏透明审计与不可变 Manifest 分离**：先运行 `gcpkg uninstall --purge-host --dry-run <port>` 预览 `store_artifacts`、`host_will_remove` 与 `host_kept_safe`（附保留原因），确认无误后再执行真实清理；`--force` / `rebind` 引发的可变宿主状态演进写入独立 `.gcpkg/host-state/<output_key>.json`，保持已发布 `<store>/manifest/<output_key>.json` 100% 不可变。

```bash
# 仅清理 Store 投影与槽位（安全默认，0 触碰宿主机）
gcpkg uninstall ports/zlib--madler

# 审计并安全清理确由 gcpkg 新装且 0 共享/0 宿主反向依赖的 OS 渠道包
gcpkg uninstall --purge-host --dry-run ports/zlib--madler
gcpkg uninstall --purge-host ports/zlib--madler
```

---

## 4. `scope` 作用域、本地重定位与跨机迁移

### 4.1 `scope = "store"` vs `scope = "system"`

| `scope` | 含义 | 可移植性 | 迁移行为 |
| --- | --- | --- | --- |
| `"store"`（默认） | 全部产物严格落在 `<store>/pkg/<key>/` 内 | `portable: true` | 可直接按 ABI 四级状态机重定位并迁移到新路径或远端主机 |
| `"system"` | 宿主机外部绑定、OS 包管理器渠道或驱动/udev 边界（`sys-ports/*`） | `portable: false` | 跨机迁移不盲拷符号链接：普通库默认报 `E_NON_PORTABLE_SYSTEM_DEP`（可用 `--rebuild-portable` 切源码重建）；`sys-ports/*` 在目标机原地探测校验 |

### 4.2 重定位与跨机迁移命令

首次使用前按需安装重定位与迁移插件（以及所需的远端协议如 `plugins/store[ssh]`）：

```bash
PORTS="./plugins:./sys-ports:./ports"
gcpkg install --ports "$PORTS" plugins/migrate 'plugins/store[ssh]'
```

常用操作：

```bash
# 1. 审计 Store 中所有包的迁移级别（reuse-direct / rewrite-prefix / patchelf / rebuild）
gcpkg migrate-info
gcpkg migrate-info ports/pkgconf/cli

# 2. 同机目录搬家或离线拷贝后的本地重定位（先 --dry-run 预览）
gcpkg relocate /old/store /new/store --dry-run
gcpkg relocate /old/store /new/store

# 3. 细粒度跨机迁移：仅推送指定包及其 runtime_dependencies 闭包（不含编译器与 build_deps！）
gcpkg migrate /local/store ssh://ops@hostB:22/opt/store \
  --pkg=my-service \
  --with-gcpkg \
  --ssh-key=~/.ssh/id_ed25519

# 4. 从远端 Store 拉回本地
gcpkg migrate ssh://ops@hostB:22/opt/store /local/store --pkg=my-service
```

> **架构保证**：`plugins/store/*`（纯传输）与 `plugins/relocate/*`（纯本地重写）彼此零依赖，由上层 `plugins/migrate` 组合编排；跨机传输严格采用**单调叶优先两阶段原子提交**（先写入远端 `.gcpkg/incoming/<tx-id>/` 并校验 `ImmutableOutputRef` 摘要，再在远端锁保护下按拓扑叶优先顺序原子移动 `pkg/` → `manifest/`），任意时刻断网不损坏现网 Store；`DeployClosure` 严格仅搬运运行闭包（构建发布期已将 `consume → runtime` 固化进目标 `runtime_deps`，不搬运编译器与开发头文件）；静态 `ArtifactNode` 剪枝允许在卸载 Stage-0 后仍复用已固定/接受为 `BootstrapRoot` 的 Stage-2 工具链；且严禁跨机拷贝 `.gcpkg/installed-plugins.json`，提交后在目标 Store 本地按权威 `manifest/*.json` 增量刷新索引。
