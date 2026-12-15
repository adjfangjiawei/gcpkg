# 项目工作流（Projects）

项目管理命令由 `plugins/workspace` 提供。首次在空 Store 中使用前先安装该插件：

```bash
gcpkg install --ports ./plugins:./sys-ports:./ports plugins/workspace
```

安装后即可使用 `new`、`init`、`add`、`remove`、`set`、`configure`、`build`、`workspace`、`inject`、`port` 等项目与同构工作区命令。

> 单项目 `gcpkg.yaml` 与多级嵌套 `workspace.yaml` 同构：可在同一项目中直接声明 `members:` 与 `targets:`，通过两阶段 `gcpkg configure`（零编译直接由依赖图生成 `build.ninja` 与 `compile_commands.json`）→ `gcpkg build` / `ninja -C <build_dir>` → `gcpkg workspace install --prefix/--to-store` 完成端到端元构建。详见 [MANAGED_WORKSPACES.md](MANAGED_WORKSPACES.md)。

---

## 1. 创建项目与管理依赖

```bash
# 创建新项目骨架（生成 gcpkg.yaml、src/ 与私有端口目录 gcpkg-ports/）
gcpkg new apps/demo --name=demo

# 或在已有目录初始化 gcpkg.yaml
gcpkg init

# 添加、查看与移除依赖
gcpkg add ports/zlib--madler@1.3.1 ports/fmt--fmtlib -C apps/demo
gcpkg add github:ocornut/imgui@v1.91.5 -C apps/demo
gcpkg remove ports/zlib--madler -C apps/demo

# 持久化设置包构建选项
gcpkg set ports/fmt--fmtlib:shared=true -C apps/demo

# 在项目内创建新的私有 schema: 2 端口脚手架（features.yaml + build.lua + use.lua）
gcpkg port mylib -C apps/demo

# 安装依赖、构建项目并生成项目根 compile_commands.json 与 .clangd
gcpkg build apps/demo --ports ./plugins:./sys-ports:./ports
```

---

## 2. 三层端口作用域与两层依赖清单

### 端口发现作用域（同名端口按优先级先命中者生效）

| 优先级 | 作用域 | 路径 | 可见范围 |
| --- | --- | --- | --- |
| 1 | 项目私有 | `<project>/gcpkg-ports/<port-id>/` | 仅当前项目 |
| 2 | 用户级 | `$GCPKG_HOME/ports/<port-id>/` | 本机所有项目 |
| 3 | 公共/外部根 | `--ports`、`GCPKG_PORTS` 与内置 `{plugins,sys-ports,ports}` | 所有项目 |

### 依赖清单作用域

| 清单位置 | 生效条件 |
| --- | --- |
| `<project>/gcpkg.yaml` 的 `dependencies:` | 默认始终生效 |
| `$GCPKG_HOME/gcpkg.yaml` 的 `dependencies:` | 当项目 `gcpkg.yaml` 声明 `inherit_global: true` 时合并生效（项目声明优先） |

---

## 3. 项目清单 `gcpkg.yaml` 完整示例

任何直接依赖或传递依赖的版本、模式、特性、编译宏、构建参数与依赖增删都可以在 `gcpkg.yaml` 中声明式覆盖，无需改动公共端口源码。不同选项组合会自动生成独立的输入寻址 Store Key，在同一 Store 中共存互不覆盖：

```yaml
schema: 2
name: demo
inherit_global: false
strict_versions: false
frozen_lockfile: false

# 声明项目内层构建系统（支持多系统按顺序串联）
systems: ["cmake"]

# 项目级 @capability 提供者覆盖（可选）
providers:
  "@http": "plugins/acquire/curl-http"

dependencies:
  - ports/fmt--fmtlib@11.2.0
  - ports/ffmpeg/avcodec[shared,x264]
  - ports/curl
  - github:ocornut/imgui@v1.91.5

# 对直接依赖或传递依赖进行精细覆盖
options:
  "*":
    build_type: Release
    pic: true
  ports/fmt--fmtlib:
    shared: true
  ports/openssl/crypto:
    version: "3.4.1"                 # 覆盖传递依赖版本
    env:
      CFLAGS: "-O3"
  ports/opencv/core:
    defines:
      BUILD_LIST: "core,imgproc"     # 覆盖 CMake -D 定义
    add_dependencies: ["ports/eigen"]
  ports/ffmpeg/avcodec:
    args: ["--enable-network"]
    remove_args: ["--disable-network"]
```

### 常用可覆盖选项

| 分类 | 字段 |
| --- | --- |
| 身份与来源 | `version`、`mode`、`source`（`url`/`git`/`ref`/`tag`/`commit`/`branch`/`dir`/`sha256`/`strip`/`url_template`） |
| 链接与构建类型 | `linkage`（`static`/`shared`/`both`）、`shared`/`static`、`build_type`、`pic`、`kind`、`generator`、`source_subdir` |
| 参数与宏 | `defines` / `remove_defines`（CMake）、`options` / `remove_options`（Meson）、`args` / `build_args` / `remove_args`、`vars` / `targets` / `install_target`（Make） |
| 环境与标志 | `env`、`cflags`、`cxxflags`、`cppflags`、`ldflags` |
| 依赖与特性 | `features`、`dependencies`、`add_dependencies`、`remove_dependencies`、`dep_providers` |
| 扩展与行为 | `patches`、`skip_post_install`、`exports` |

也可通过命令行写入或临时覆盖：

```bash
gcpkg set ports/fmt--fmtlib:shared=true -C apps/demo
gcpkg build apps/demo --ports ./plugins:./sys-ports:./ports -o '*:build_type=Debug'
```

---

## 4. 任意版本解析与零样板内联依赖

### 版本解析顺序（`PORT@VERSION`）

1. 项目 `gcpkg.yaml` 中显式配置的 `source`（`url`/`git`/`dir`）；
2. 端口 `features.yaml` 中声明的固定版本与校验摘要；
3. 端口 `url_template`（自动替换 `{version}` 及 `v`/下划线变体）。

开启 `strict_versions: true` 或命令行传 `--strict-versions` 时，仅允许端口 `features.yaml` 显式声明的版本。

### 零样板内联依赖（需安装 `plugins/adhoc`）

无需编写本地端口目录，即可在 `dependencies:` 中直接引用外部源码：

```yaml
dependencies:
  - github:nlohmann/json@v3.11.3
  - git:https://github.com/org/repo.git@v2.0
  - url:https://example.com/libfoo-1.2.0.tar.gz
  - local:../vendor/mylib
```

---

## 5. 锁文件 `gcpkg.lock` 与前置校验（`--frozen`）

每次 `gcpkg build` 完成后会在项目根目录生成 `<project>/gcpkg.lock`（JSON 格式），精确锁定：
- 每个直接与传递依赖的四元组身份 `(port_id, version, mode, feature_hash, profile_id)`；
- 最终解析出的 `slot_key`、构建期插件版本与 `provider_overrides`。

在 CI 或可复现发布环境中，可启用前置校验：

```bash
gcpkg build apps/demo --frozen --ports ./plugins:./sys-ports:./ports
```

或在 `gcpkg.yaml` 中设置 `frozen_lockfile: true`。前置校验在**执行任何下载或编译之前**对照 `gcpkg.lock` 比对完整的四元组构图计划，任何版本、模式、特性或提供者漂移都会立即中断并报告差异。

---

## 6. 编译数据库（`compile_commands.json`）

- **两阶段原生工作区模式**：`gcpkg configure` 在**配置阶段（零编译）**即可直接基于统一依赖图写出 `<root>/compile_commands.json`、`<build_dir>/compile_commands.json` 与 `.clangd`，IDE/`clangd` 无需等待首次编译即可跨嵌套子工作区与外部 Store 依赖精准跳转。
- **内层构建系统托管模式**：`gcpkg build <project>` 自动汇总内层构建系统原生 compdb、编译拦截记录与依赖 manifest 中的 compdb，归一化文件路径后写出 `<project>/compile_commands.json` 与 `.clangd`。

详见 [MANAGED_WORKSPACES.md](MANAGED_WORKSPACES.md)、[DEPENDENCY_INJECTION.md](DEPENDENCY_INJECTION.md) 与 [TOOLCHAIN.md](TOOLCHAIN.md)。
