# 远程开发、多协议 Store 与嵌入式治理（Remote & Embedded）

`gcpkg` 将远程 Store 传输、分布式编排与嵌入式烧录/监控/调试全部建模为正交可插拔插件，使本地单机、跨机 GPU 推理集群、嵌入式 Linux 板卡与裸机 MCU 共享一致的工作流。

---

## 1. 远程 Store 传输协议插件（`@store:<scheme>`）

使用任何远程 `--store <scheme>://...` 之前，须先在本地控制端 Store 中安装对应协议插件（未安装时立即报 `E_STORE_PROTOCOL_NOT_INSTALLED`）：

```bash
PORTS="./plugins:./sys-ports:./ports"

# 安装 SSH 协议（自动拉入显式依赖 ports/openssh--openssh 与 @container:tar）
gcpkg install --ports "$PORTS" 'plugins/store[ssh]'

# 按需安装其他协议插件
gcpkg install --ports "$PORTS" 'plugins/store[websocket]'   # ws:// / wss://（依赖 ports/libwebsockets--warmcat）
gcpkg install --ports "$PORTS" 'plugins/store[adb]'         # adb://（依赖 ports/android-platform-tools）
gcpkg install --ports "$PORTS" 'plugins/store[cas]'         # 内容寻址分块增量同步与断点续传
```

### 支持的远程通信范式

| 协议 / 范式 | URI 示例 | 底层机制与适用场景 |
| --- | --- | --- |
| **SSH（`ssh-stdio` / `ssh-exec`）** | `ssh://user@host[:port]/opt/store` | `ssh-stdio` 经单条 SSH 复用全双工 NDJSON JSON-RPC 2.0 + 分帧二进制流（零开放端口、复用 `~/.ssh/config` 与 `ssh-agent`）；`ssh-exec` 面向极简无常驻进程目标机 |
| **WebSocket / TCP RPC** | `ws://host:port/store` / `wss://...` | 全双工低延迟 RPC，适合内网构建集群、多 Agent 并发连接与受控容器网 |
| **ADB 设备直连** | `adb://<serial>/data/local/tmp/gcpkg-store` | 直连 Android 真机或带 ADB 的嵌入式板卡维护与运行包 |
| **CAS 分块增量同步** | `plugins/store/cas` | 对大型产物（LLVM、Chromium、CUDA 运行库）按块 SHA-256 差量同步与断点续传，并支持对接只读 HTTP/S3/OCI 缓存 |

---

## 2. 远程安装、构建位置策略与两阶段原子提交

当 `--store` 指向远程 URI 时，控制端、构建端与目标端三者的依赖完全隔离：

| 场景 | 控制端 Store | 构建主机 | 远程目标 Store |
| --- | --- | --- | --- |
| **`--build-where=local`（本地/交叉编译后推送）** | `plugins/store[<scheme>]` + `plugins/migrate` | 使用 `build_dependencies@host` + 目标画像编译 `P` 与 `runtime_dependencies@target` | **仅接收 `runtime_dependencies` 与 `P` 的重定位产物**；目标机 **0 编译器、0 CMake、0 Ninja、0 `build_dependencies`** |
| **`--build-where=remote`（远端原地编译）** | `plugins/store[<scheme>]`（同步最小端口定义与源码缓存） | 远端 `gcpkg` 安装 `build_dependencies` 并本地构建 | 远端落盘产物与 `runtime_dependencies` |
| **`gcpkg run --store ssh://B/s P`** | `plugins/store[ssh]` | 无 | 仅运行远端 B 已安装的 `P` 与其 `runtime_dependencies` 闭包（零 `--ports` 路径透传） |

### 关键配置与参数

```yaml
# config.yaml 或 gcpkg.yaml
remote:
  store: "ssh://dev@build-server:22/srv/gcpkg-store"
  transport: "ssh-stdio"      # ssh-stdio | ssh-exec | tcp-rpc
  build_where: "auto"         # auto | remote | local
  sync_gcpkg: "auto"          # auto | always | never（同步前先执行 ABI 校验，不兼容报 E_REMOTE_GCPKG_ABI_MISMATCH）
  gcpkg_dir: "/opt/gcpkg-runtime"
  sync_ports: "minimal"       # minimal | full | never
  ssh_key: "~/.ssh/id_ed25519"
```

### 远程运行时可靠性保障与交互式日志/焦点穿透

- **两阶段原子远端提交**：流式推送先落盘至 `<remote-store>/.gcpkg/incoming/<tx-id>/` 并完成完整性校验，校验通过后在远端 OS 锁保护下按“先原子移动 `pkg/` → 再原子移动 `manifest/`”提交；任意时刻断网不影响现网 Store。
- **双流分离与 `GCPKG_CTRL_V1` 实时控制帧**：远端 SSH 执行默认使用 `ssh -T` 保持 `stdout`/`stderr` 严格双流分离与字节原样透传（仅 `stdin_mode: pty` 且已装 `plugins/io/pty` 时才启用 `ssh -tt`），协调器全生命周期持续排空全部远端输出并带 `[<host>:<alias>]` 前缀落盘，透传随机 `GCPKG_CTRL_NONCE` 解析 `READY`（含 `--advertise-host` 动态端口与可路由地址）、`INPUT_WAIT` 与 `INPUT_DONE`。
- **远端插件输入焦点切换**：当远端机器上的可执行插件调用 `ctx.wait_input(...)` / `ctx.read_input_line(...)` 等待输入时，本地控制端实时高亮提示；按 `Ctrl+] f <alias>`（或 `Ctrl+] 1..9` / `Ctrl+] Tab`）即可将键盘输入经加密信道精准路由至该远端端口，按 `Ctrl+] e` 可发送远端 EOF，`kind = "secret"` 绝不落盘。详见 [PLUGINS_AND_RUNTIME.md](PLUGINS_AND_RUNTIME.md)。
- **远端进程组回收与 TTL 心跳租约**：控制端退出、按 `Ctrl+C` 或网络断开时，远端监督进程自动回收整个进程组，防止 GPU 显存或后台浏览器进程泄漏。
- **无 GPU 构建机向有 GPU 远端部署**：在无 GPU 的 CPU 机器 A 上编译依赖 `ports/nv-codec-headers--ffmpeg` 或 `ports/cuda-toolkit--nvidia` 的包（运行期插件使用 `plugins.compile`，不在 A 上 `dlopen`），部署到 GPU 机器 B 时跳过拷贝 `scope=system` 的 `sys-ports/nvidia-driver`，改为在 B 本机原地执行 `nvidia-driver[probe]` 校验真实驱动 ABI。
- **远程 Port 注册表对称扩展**：与 `@store:<scheme>` 对称，可通过 `plugins/registry/http`（`@port-registry:http` / `@port-registry:https`）挂载远程 HTTP 端口注册表，详见 [PORTS.md](PORTS.md)。

---

## 3. 两层嵌入式与裸机 MCU 治理

### 3.1 第一层：嵌入式 Linux / SBC（Raspberry Pi、Jetson、RK3588、Android 等）

有操作系统与文件系统，但通常无本地编译器：
1. 在宿主机或强力构建机交叉编译（如 `--target="os=linux,arch=aarch64,libc=glibc,stdlib=libstdc++"` 或 Android API 29 画像）；
2. 通过 `plugins/store/ssh` 或 `plugins/store/adb` 推送纯 `runtime_dependencies` 闭包并在目标设备直接运行。

### 3.2 第二层：裸机 / RTOS MCU（STM32、ESP32、nRF52/53、RP2040/RP2350、RISC-V 等）

设备无操作系统与 Store，全流程按四个正交阶段闭环，所有烧录、串口与调试能力均由独立插件提供：

```text
[1. 交叉构建] ──▶ [2. 烧录 Flash] ──▶ [3. 串口/RTT 监控] ──▶ [4. 无头调试]
交叉工具链+HAL     plugins/flash/*      plugins/monitor/*     plugins/debug/*
```

| 物理通道 / 协议 | 插件 / 底层工具端口 | 权限与作用域 |
| --- | --- | --- |
| **SWD / JTAG 调试探针** | `plugins/flash/probe-rs`、`plugins/flash/openocd` | 工具本身 `scope = "store"`；Linux `/etc/udev/rules.d/` 与 Windows WinUSB 规则为 `sys-ports/*`（`scope = "system"`） |
| **USB Bootloader（DFU / UF2）** | `plugins/flash/dfu-util`、`plugins/flash/picotool` | 同上 |
| **USB-UART 串口 Bootloader** | `plugins/flash/esptool` | 同上 |
| **SPI/I2C 外部 Flash 编程器** | `plugins/flash/flashrom` | 同上 |
| **串口 / RTT 监控与调试** | `plugins/monitor/{serial,rtt}`、`plugins/debug/{gdb-mi,lldb-dap}` | 输出结构化日志供无头脚本或 AI Agent 自动判定 |

项目配置与 Remote HIL（远端硬件在环）示例：

```yaml
targets:
  stm32f4-dev:
    profile: "os=none,arch=armv7,abi=eabihf"
    flash:
      backend: probe-rs        # probe-rs | openocd | dfu-util | esptool | picotool | flashrom
      chip: STM32F407VGTx
      protocol: swd
    monitor:
      backend: rtt             # serial | rtt
      port: /dev/ttyUSB0
      baud: 115200
```

由于传输层（`plugins/store/{ssh,websocket}`）与烧录/监控插件完全正交，开发机或云端构建机可以交叉产出 `.elf` 后，经 SSH 转发至连接着实体开发板的远端实验室主机执行烧录，并将 RTT/串口日志实时流回本地。
