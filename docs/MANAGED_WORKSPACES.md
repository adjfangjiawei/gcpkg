# 同构嵌套工作区与两阶段元构建（Managed & Nested Workspaces）

`plugins/workspace` 提供与 `port` **结构同构**的递归嵌套工作区能力以及两阶段依赖图元构建（`gcpkg configure` → `build.ninja` + `compile_commands.json` → `gcpkg build` / `gcpkg workspace install`），同时完整保留多仓库托管模式（每个子仓库可继续保留自身的 CMake、Meson、GN、Conan、Makefile 或 Ninja 构建脚本，仓库内 tracked 源码不被改写）。

使用工作区命令前，需在 Store 中安装 `plugins/workspace`（默认已携带 `plugins/systems/ninja` 提供 `@build-generator:ninja`；如需自动执行 Git 同步，同时安装 `plugins/vcs/git`）：

```bash
PORTS="./plugins:./sys-ports:./ports"
gcpkg install --ports "$PORTS" plugins/workspace plugins/vcs/git
```

---

## 1. 同构嵌套工作区模型（Isomorphic Nested Workspaces）

任意深度的子目录均可声明自己的 `workspace.yaml` 或 `gcpkg.yaml`，父工作区通过 `members:` 递归包含子工作区（`workspace` 与 `port` 在依赖模型与导出契约上同构）：

- **三正交依赖维度**：`build_dependencies`（构建期工具/插件）、`consume_dependencies`（编译/链接期外部 Store 依赖，带 `visibility: private | public` 闭包传播）、`runtime_dependencies`（运行期动态库/资产）；
- **继承与覆盖**：根工作区声明的 `defines`、`compile_flags`、`options`、`providers`、`features`、`modes` 自动向下继承，子工作区声明优先覆盖；
- **严格校验**：存在嵌套环报 `E_WORKSPACE_CYCLE`，非法或越界 `members` 报 `E_WORKSPACE_INVALID_MEMBER`，全图重名目标报 `E_WORKSPACE_DUPLICATE_TARGET`，请求未安装的生成器报 `E_GENERATOR_NOT_INSTALLED`；
- **双向可消费契约**：工作区既可作为本地开发容器，也可通过 `gcpkg workspace install --to-store` 直接原子提交为不可变 Store 产物（附带 `share/gcpkg/use.lua` 双通道 `consume`/`activate` 导出）。

```yaml
# root-ws/workspace.yaml
schema: 2
workspace: "root-ws"
version: "1.0.0"
generator: "ninja"
defines: ["ROOT_FLAG=1"]
members:
  - "libs/core"       # 子工作区内部可继续嵌套 members: ["detail", "math"]
  - "apps/cli"
```

```yaml
# libs/core/math/workspace.yaml
schema: 2
workspace: "math"
targets:
  - name: "math"
    kind: "static_lib"        # static_lib | shared_lib | executable | header_only | custom
    sources: ["src/math.c"]
    public_includes: ["include"]
    public_defines: ["MATH_API=1"]
    std: "c11"
    pic: true
    dependencies:
      - { target: "libs/core/detail:detail", visibility: "private" }
    install_headers:
      - { src: "include/math_api.h", rel: "math_api.h" }
```

---

## 2. 两阶段元构建：`configure` → `build` / `install`

### 阶段 1：配置期（`gcpkg configure` / `gcpkg workspace configure`）— 零编译

```bash
gcpkg configure [ws_dir] [--build-dir DIR] [--generator ninja] [--ports ...] [--store ...]
```

配置阶段**不编译任何目标文件**，仅完成：
1. 递归解析嵌套 `workspace.yaml` / `gcpkg.yaml` 树并合并继承配置；
2. 经四元组 DAG 解析并安装缺失的外部 Store 依赖、工具链与 `@build-generator:ninja`；
3. 求解统一的 **Workspace × Port 依赖图**（严格计算 `VisibilityClosure`：仅 `public` 边向上/向下传递 `public_includes`/`public_defines`）；
4. 直接写出自包含的 `<build_dir>/build.ninja`、**配置期即就绪的** `<root>/compile_commands.json` 与 `<build_dir>/compile_commands.json`、`<root>/.clangd`、`<build_dir>/gcpkg-graph.json` 及 `.gcpkg/inject/`。

### 阶段 2：构建期与安装期（`gcpkg build` / `ninja -C` / `gcpkg workspace install`）

```bash
# 方式 A：通过 gcpkg 增量构建（未配置时自动先执行阶段 1 configure）
gcpkg build [ws_dir] [-j N] [--build-target <id>]

# 方式 B：直接调用生成的自包含 Ninja 脚本
ninja -C <ws_dir>/.gcpkg/build

# 安装到自定义前缀（include/、lib/、bin/）
gcpkg workspace install [ws_dir] --prefix ./dist

# 原子提交到不可变 Store（与 port 同构，可通过 gcpkg verify --full 校验）
gcpkg workspace install [ws_dir] --to-store --store <STORE>
```

---

## 3. 多仓库托管工作区（Legacy / Multi-Repo Mode）

对于已存在独立构建系统的多仓库项目，继续支持通过 `repos:` 与 `systems:` 串联托管：

```text
ws/
├── workspace.yaml              # 工作区与多仓库声明
├── workspace.lock              # 跨仓库状态与版本锁
├── repos/<name>/               # 各托管子仓库
├── .gcpkg/
│   ├── inject/<name>/          # 每个子仓库独立的依赖注入文件
│   ├── build/                  # 两阶段 build.ninja 或单仓库构建目录
│   ├── prefix/<name>/          # 每个子仓库的安装输出前缀
│   ├── compdb/<name>.json      # 单仓库编译数据库副本
│   └── logs/                   # 构建日志
└── compile_commands.json       # 工作区根统一编译数据库
```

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
| `members` | 递归嵌套子工作区相对路径列表（子目录含 `workspace.yaml` 或 `gcpkg.yaml`） |
| `targets` | 工作区原生声明的编译目标（`static_lib`/`shared_lib`/`executable`/`header_only`/`custom`） |
| `generator` | 阶段 1 配置生成的构建器能力名（默认 `ninja`，解析 `@build-generator:<name>`） |
| `build_dependencies` / `consume_dependencies` / `runtime_dependencies` / `packages` | 正交外部 Store 依赖声明 |
| `repos[].name` | 多仓库托管子仓库标识名 |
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

## 4. 常用工作区命令

```bash
# 创建工作区骨架（生成 workspace.yaml）
gcpkg workspace new ws

# 递归查看嵌套工作区树与本地状态（在工作区目录内可用短别名 gcpkg tree / gcpkg status）
gcpkg workspace tree
gcpkg workspace status

# 阶段 1 配置：零编译生成 build.ninja、compile_commands.json 与 .clangd
gcpkg configure

# 阶段 2 增量构建
gcpkg build

# 安装到 --prefix 或原子提交至 --to-store
gcpkg workspace install --prefix ./dist
gcpkg workspace install --to-store

# 同步或更新远端仓库（需已安装 plugins/vcs/git）
gcpkg workspace sync
```

更多注入细节与 Conan 串联配置，见 [DEPENDENCY_INJECTION.md](DEPENDENCY_INJECTION.md) 与 [CONAN.md](CONAN.md)。
