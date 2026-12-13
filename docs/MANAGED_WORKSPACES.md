# 多仓库托管工作区（Managed Workspaces）

托管工作区用于统一维护多个关联仓库的同步、依赖排序、构建注入与总编译数据库。每个子仓库继续保留自身的 CMake、Meson、GN、Conan、Makefile 或 Ninja 构建脚本，仓库内的 tracked 源码不会被改写。

使用工作区命令前，需在 Store 中安装 `plugins/workspace`（如需自动执行 Git 同步，同时安装 `plugins/vcs/git`）：

```bash
PORTS="./plugins:./sys-ports:./ports"
gcpkg install --ports "$PORTS" plugins/workspace plugins/vcs/git
```

---

## 1. 工作区目录结构

```text
ws/
├── workspace.yaml              # 工作区与多仓库声明
├── workspace.lock              # 跨仓库状态与版本锁
├── repos/<name>/               # 各托管子仓库
├── .gcpkg/
│   ├── inject/<name>/          # 每个子仓库独立的依赖注入文件
│   ├── build/<name>/           # 每个子仓库的构建目录
│   ├── prefix/<name>/          # 每个子仓库的安装输出前缀
│   ├── compdb/<name>.json      # 单仓库编译数据库副本
│   └── logs/                   # 构建日志
└── compile_commands.json       # 工作区根统一编译数据库
```

---

## 2. `workspace.yaml` 配置示例

```yaml
schema: 2
workspace: "my-workspace"
packages:
  - "ports/zlib--madler@1.3.1"
  - "ports/openssl"

repos:
  - name: core
    url: "https://example.com/core.git"
    ref: "main"
    submodules: "recursive"
    systems: ["cmake"]
    depends: []
    packages: []

  - name: app
    path: "../app"
    systems: ["conan", "cmake"]
    conan_cmd: ["conan", "install", ".", "--output-folder=@build@"]
    depends: ["core"]
```

### 字段说明

| 字段 | 含义 |
| --- | --- |
| `workspace` | 工作区名称 |
| `packages` | 工作区级公共依赖端口列表 |
| `repos[].name` | 子仓库标识名 |
| `repos[].url` / `ref` / `commit` | 远端 Git 地址、分支/标签及固定提交 SHA（依赖 `@vcs:git` 插件同步） |
| `repos[].path` | 指向已有本地目录（相对工作区根目录） |
| `repos[].submodules` | 子模块同步策略：`recursive` / `normal` / `shallow` / `false` |
| `repos[].depends` | 工作区内其他子仓库名称，决定跨仓库拓扑构建顺序 |
| `repos[].packages` | 该子仓库额外需要的端口依赖 |
| `repos[].systems` | 内层构建系统序列（如 `["cmake"]`、`["conan", "cmake"]`、`["meson"]`、`["gn"]`） |
| `repos[].commands` / `conan_cmd` | 覆盖对应内层构建系统的命令（支持 `@src@`、`@build@`、`@prefix@`、`@inject@`、`@toolchain@` 等变量展开） |
| `repos[].exports` | 相对 `install_prefix` 额外导出的 `include`/`lib`/`bin` 路径 |
| `repos[].install_prefix` / `build_dir` | 覆盖默认 `.gcpkg/prefix/<name>` 与 `.gcpkg/build/<name>` 目录 |

---

## 3. 常用工作区命令

```bash
# 创建工作区骨架（生成 workspace.yaml）
gcpkg workspace new ws

# 查看工作区各仓库本地状态（在工作区目录内可用短别名 gcpkg status / gcpkg tree）
gcpkg workspace status
gcpkg status
gcpkg tree

# 同步或更新远端仓库（需已安装 plugins/vcs/git；在工作区目录内可用短别名 gcpkg sync / gcpkg update）
gcpkg workspace sync
gcpkg sync
gcpkg update

# 按拓扑顺序安装依赖、生成注入文件并构建全部子仓库
gcpkg workspace build --ports ./plugins:./sys-ports:./ports
```

---

## 4. 构建与跨仓库依赖传递流程

执行 `gcpkg workspace build` 时按以下确定性步骤进行：

1. **解析并安装依赖**：汇集 `workspace.yaml` 的 `packages` 与各子仓库 `gcpkg.yaml` 的依赖，经四元组 DAG 安装至 Store（若子仓库开启 `frozen_lockfile` 或传 `--frozen`，先在构图期完成锁文件校验）；
2. **生成隔离注入目录**：为每个子仓库生成 `.gcpkg/inject/<name>/`，仅激活当前 Store 中已安装的对应构建系统插件（请求了尚未安装的构建系统时自动先安装到 Store）；
3. **跨仓库产物传递**：上游子仓库构建并安装到 `.gcpkg/prefix/<name>/` 后，自动扫描其 `include/`、`lib/`、`bin/` 与静态库，注入下游子仓库的 CMake/Meson/GN/Makefile/Env 配置中（静态库严格按“依赖者在前、被依赖者在后”排列）；
4. **顺序执行内层系统**：对声明多系统的子仓库（如 `systems: [conan, cmake]`），共用同一份 `env` 与注入目录按顺序执行；
5. **聚合编译数据库**：合并拦截器记录、各系统原生 compdb 与依赖 manifest compdb，同时写出单仓库副本与工作区根 `compile_commands.json`。

更多注入细节与 Conan 串联配置，见 [DEPENDENCY_INJECTION.md](DEPENDENCY_INJECTION.md) 与 [CONAN.md](CONAN.md)。
