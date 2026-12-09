# 项目工作流

gcpkg 提供类似 pnpm 的项目命令：创建项目、添加依赖、选择版本、锁定解析结果、构建项目并生成统一编译数据库。

## 创建与依赖

```bash
gcpkg new apps/demo --name=demo
gcpkg init
gcpkg add zlib@1.2.13 -C apps/demo
gcpkg add jansson@2.14 libnvme -C apps/demo
gcpkg add --local mylib -C apps/demo
gcpkg add -g bzip2
gcpkg remove zlib -C apps/demo
gcpkg list -C apps/demo
gcpkg versions zlib
gcpkg install -C apps/demo
gcpkg build apps/demo --ports ./ports
```

`gcpkg new` 生成 `gcpkg.lua`、`gcpkg.yaml`、`gcpkg.lock` 的骨架、源码目录和 `gcpkg-ports/`。`gcpkg add` 只修改托管依赖区块，保留文件其余内容。`gcpkg install` 不带参数时安装当前项目全部依赖；带 port 名时安装单个 port 到 store。

`-C DIR` 从其他目录操作项目；`-g` 写用户级依赖清单；`--local` 在项目中创建私有 port。

## 两个作用域

port 定义与依赖清单分别有作用域：

| port 作用域 | 位置 | 可见性 |
| --- | --- | --- |
| project | `<project>/gcpkg-ports/<name>/` | 当前项目 |
| user | `$GCPKG_HOME/ports/<name>/` | 本机所有项目 |
| public | `--ports`、`GCPKG_PORTS`、引擎 `ports/` | 所有项目 |

| 依赖清单 | 位置 | 生效条件 |
| --- | --- | --- |
| 项目特有 | `<project>/gcpkg.yaml` 的 `dependencies:` | 默认生效 |
| 用户级 | `$GCPKG_HOME/gcpkg.yaml` 的 `dependencies:` | 项目写 `inherit_global: true` |

同名依赖以项目声明优先。`gcpkg list` 会标出每个依赖实际命中的作用域。

## 版本（任意版本，仅需在项目中设置）

```bash
gcpkg versions fmt
gcpkg add fmt@10.2.1 -C apps/demo
gcpkg add zlib@1.2.13 -C apps/demo
gcpkg build apps/demo
```

`PORT@VERSION` 会按以下优先级解析真实上游源码，并生成独立的 store key、prefix 和 manifest：

1. 项目 `gcpkg.yaml` 中显式配置的 `url:` / `git:` / `dir:` / `ref:` / `commit:`；
2. `ports/<name>/features.yaml` 中 `versions:` 声明的固定版本与 SHA256；
3. `ports/<name>/build.lua` 的默认版本；
4. 显式 `url_template` 或自动从 `build.lua` 默认 URL 推导版本模板（支持 `v` 前缀、下划线如 Boost `1_81_0`、短横线以及 GitHub `branch:<name>` / `commit:<sha>`）。

不同项目可以锁定同一库的不同版本，也可以在项目 `options:` 中直接覆盖**传递依赖**的版本（例如依赖 `curl` 的同时指定 `options.openssl.version: "3.3.2"`）。如需严格只允许 `features.yaml` 显式列出的版本，可加 `--strict-versions` 或在 `gcpkg.yaml` 中设 `strict_versions: true`。

## 项目级包选项覆盖（拒绝硬编码）

任何包的可配置选项都可以在项目 `gcpkg.yaml` 的 `options:`（或内联在 `dependencies:` map 中）或通过 `gcpkg set` / `-o` 覆盖，无需修改 `ports/<name>/build.lua`：

```yaml
dependencies:
  - opencv@4.10.0
  - ffmpeg@7.1
  - github:ocornut/imgui@v1.91.5

options:
  "*":                       # 项目级全局默认选项
    build_type: Release
    pic: true
  opencv:
    shared: true             # 或 static: true / linkage: both
    defines:                 # 覆盖 CMake -D 定义（false 可移除默认定义）
      BUILD_LIST: "core,imgproc,imgcodecs,dnn,videoio"
      WITH_EIGEN: "ON"
    add_dependencies: ["eigen"]
    skip_post_install: false
  ffmpeg:
    args: ["--enable-network", "--enable-programs"]
    remove_args: ["--disable-network", "--disable-programs"]
    remove_dependencies: ["x265"]
  openssl:
    version: "3.3.2"         # 覆盖直接或传递依赖的版本
    env:
      CFLAGS: "-O3"
```

也可以通过命令行写入或临时覆盖：

```bash
gcpkg set opencv:shared=true opencv:defines.BUILD_LIST=core,imgproc,dnn -C apps/demo
gcpkg build apps/demo -o *:build_type=Debug -o zlib:shared=true
```

支持的可配置项包括：`version`、`source`（`url`/`git`/`ref`/`tag`/`commit`/`branch`/`dir`/`sha256`/`strip`/`submodules`/`url_template`）、`kind`（`auto`/`cmake`/`meson`/`autotools`/`make`/`gn`/`cargo`/`python`/`header`）、`shared`/`static`/`linkage`、`build_type`、`pic`、`defines`/`remove_defines`、`options`/`remove_options`（Meson）、`args`/`build_args`/`remove_args`、`vars`/`targets`/`install_target`（Make）、`generator`、`source_subdir`、`env`/`cflags`/`cxxflags`/`cppflags`/`ldflags`、`dependencies`/`add_dependencies`/`remove_dependencies`、`features`、`patches`、`pre_build_cmd`/`post_install_cmd`、`cmake_no_probe`、`configure_budget`、`skip_post_install`/`skip_tests`、`exports`。

不同选项组合会自动生成独立的变体 store key（`<name>-<version>-<hash>`），同一库同一版本的静态/动态或不同编译宏配置可在同一个 store 中共存，不会互相覆盖。

## 零样板内联包与多来源后端

无需提前在 `ports/` 中编写 `build.lua`，项目可以直接消费任意 GitHub 仓库、Git 仓库、压缩包 URL 或本地目录，`gcpkg` 会自动探测构建系统（CMake / Meson / Autotools / Makefile / GN / Cargo / Python / 纯头文件）并自动发现导出的头文件、库与编译数据库：

```yaml
dependencies:
  - github:nlohmann/json@v3.11.3
  - git:https://github.com/org/repo.git@v2.0
  - url:https://example.com/libfoo-1.2.0.tar.gz
  - local:../vendor/mylib
  - my-custom-lib

options:
  my-custom-lib:
    version: "1.4.0"
    git: "https://github.com/org/my-custom-lib.git"
    ref: "v1.4.0"
    kind: auto
    defines:
      MY_OPT: "ON"
```

## 锁文件

`<project>/gcpkg.lock` 是 JSON，记录依赖规格、`inherit_global`、port roots、store 路径，以及实际解析出的 `key`、`variant`、`version`、`scope`、`port_dir`、`source`（含实际 URL 与 SHA256）、`options` 与 `compdb_entries`。`add` / `remove` / `set` 会把 resolved 清空并标记 `pending: true`；`install` / `build` 写回完整结果。锁文件适合提交到版本库，便于协作时复现同一组依赖与配置。

## 项目构建文件

`gcpkg.lua` 可定义 `build(ctx)`；`gcpkg.yaml` 可写 `dependencies`、`features`、`ports`、`system`、`commands` 等字段。只写 `gcpkg.yaml` 时，gcpkg 按声明的 `system` 驱动 CMake、GN、Meson、Conan、Makefile 等内层系统。需要显式构建逻辑时，`ctx.inject`、`ctx.inject_dir` 与 `ctx.inner()` 可访问注入文件和内层命令链。

## 编译数据库与代理

`gcpkg build <project>` 安装依赖、构建项目，写出项目根 `compile_commands.json` 与 `.clangd`。`gcpkg compdb <project>` 只重建数据库。项目级代理配置与依赖清单共用一个 `gcpkg.yaml`，详见 [PROXY.md](PROXY.md)；工作区场景见 [MANAGED_WORKSPACES.md](MANAGED_WORKSPACES.md)。
