# 代理配置与凭据保护（Proxy）

代理能力由独立的纯本地插件 **`plugins/acquire/proxy`** 提供（仅依赖 `@os`，**零联网即可离线安装**）。所有下载插件（`plugins/acquire/libcurl`、`plugins/acquire/curl-http`）与 VCS 插件（`plugins/vcs/git`）均显式依赖 `plugins/acquire/proxy`，从而保证在防火墙内网中，第一步离线安装并配置代理后，后续全部下载与克隆操作自动走该代理。

```bash
# 第一步（完全离线）：安装代理插件，解锁 gcpkg proxy 命令
gcpkg install --ports ./plugins:./sys-ports:./ports plugins/acquire/proxy
```

---

## 1. 常用命令

```bash
# 查看当前生效的代理配置与来源
gcpkg proxy

# 测试生效代理的 host:port 监听连通性
gcpkg proxy --check

# 设置全局（Store/用户级）代理
gcpkg proxy http://proxy.example:3128 -g
gcpkg proxy http://user:pw@proxy.example:3128 -g

# 为单个项目设置代理（写入 <project>/gcpkg.yaml）
gcpkg proxy http://127.0.0.1:7890 -C apps/demo

# 取消代理配置
gcpkg proxy --unset -g
gcpkg proxy --unset -C apps/demo

# 单次命令临时覆盖或强制直连
gcpkg install --ports ./plugins:./sys-ports:./ports ports/curl --proxy=http://127.0.0.1:7890
gcpkg install --ports ./plugins:./sys-ports:./ports ports/curl --no-proxy
gcpkg install --ports ./plugins:./sys-ports:./ports ports/curl --noproxy='localhost,.internal,10.0.0.0/8'
```

支持的协议：`http://`、`https://`、`socks5://`、`socks5h://`（可内嵌认证信息，格式错误会直接报错）。`no_proxy` 为逗号分隔列表，支持精确主机名、后缀域名（`.internal`）与通配符 `*`。

---

## 2. 优先级规则

| 顺序 | 来源 | 说明 |
| --- | --- | --- |
| 1 | `--no-proxy` | 强制直连，清空全部 `*_proxy` 并设 `no_proxy=*` |
| 2 | `--proxy=URL` | 单次覆盖，不写配置文件 |
| 3 | `GCPKG_PROXY` | 当前 shell 会话环境变量 |
| 4 | `<project>/gcpkg.yaml` 中的 `proxy:` | 项目级配置 |
| 5 | Store / 用户级 `config.yaml` 中的 `proxy:` | 全局持久配置 |
| 6 | `HTTPS_PROXY` / `HTTP_PROXY` / `ALL_PROXY` | 标准系统环境变量 |
| 7 | 无 | 直接连接 |

`no_proxy` 优先级：`--noproxy` → `GCPKG_NO_PROXY` → 项目 `no_proxy` → 全局 `no_proxy` → 系统 `NO_PROXY`（系统 `NO_PROXY=*` 仅对来源 6 生效，不会静默覆盖 `gcpkg` 显式配置的代理）。

> **不改写地址**：配置中填写什么 URL，下载器与 Git 就严格使用什么 URL，不会猜测宿主网关或静默回退直连；不可达时快速预检会直接报告清晰错误（设 `GCPKG_PROXY_CHECK=0` 可跳过预检）。

---

## 3. 强制下发与零凭据泄漏

为确保“配置了代理”等价于“请求真正经过代理”且不泄露密码：
- **私有 `.curlrc` 下发**：`curl` 以 `-q -K <private-.curlrc>` 启动，忽略宿主机 `~/.curlrc` 与残留环境覆盖；私有文件权限严格设为 `0600`（目录 `0700`），并同时设置 `CURL_HOME` 覆盖子进程；
- **Git 显式注入**：通过 `GIT_CONFIG_COUNT` / `GIT_CONFIG_KEY_0=http.proxy` / `GIT_CONFIG_VALUE_0` 覆盖 `~/.gitconfig`；
- **零凭据泄漏与脱敏**：凭据绝不出现在进程 `argv`、`ps aux`、构建日志或 `manifest.json` 中；支持通过 `GCPKG_SECRET_<NAME>` + `ctx.secret(name)` 注入，日志与错误输出中的所有 `scheme://user:pass@host` 均由微内核 `sandbox.lua` 自动脱敏为 `scheme://***@host`。
