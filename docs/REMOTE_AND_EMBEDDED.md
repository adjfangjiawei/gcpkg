# 远程开发、多范式传输与嵌入式烧录治理设计

本文档定义 `gcpkg` 作为**面向 AI Agent 的无头 IDE（Headless IDE for Agents）**在异构开发场景下的统一远程与嵌入式治理架构，覆盖：

1. **三类可配置远程通信范式**（全部支持，通过配置项切换）；
2. **构建位置策略**（`auto` / `remote` / `local`）与**远端 `gcpkg` 运行时部署控制**；
3. **嵌入式 Linux 与裸机/RTOS MCU 的交叉构建、烧录、串口监控与无头调试治理**。

> **实施节奏**：当前阶段优先完成全量 port 注册表的底层治理（Step 1）；本文档作为统一设计基线，在核心治理完成后按模块落地实现。

---

## 1. 远程通信范式（可配置多后端）

不同开发与企业网络环境对通信方式有截然不同的约束（跳板机/零开放端口 vs 极简容器 vs 内网高速构建集群）。`gcpkg` 抽象统一的 `gcpkg.transport` 逻辑协议层，**同时支持三种传输范式，并通过配置项 `remote.transport`（或命令行 `--transport=...`）切换**：

| 范式标识 | 传输机制 | 适用场景 | 优缺点 |
| --- | --- | --- | --- |
| **`ssh-stdio`（推荐默认）** | 通过标准 SSH 拉起远端 `gcpkg serve --stdio --store <dir>`（或附着远端 Unix Socket `<store>/run/gcpkgd.sock`），在单一全双工信道上运行 **NDJSON JSON-RPC 2.0 + 分帧二进制流** | 日常远程开发、强力远端构建机、多跳板机（`ProxyJump`）、Agent 实时交互 | 零防火墙端口、零额外鉴权（复用 `~/.ssh/config` 与 `ssh-agent`）；原生支持全双工结构化日志/工具溯源、任务取消、双向文件/compdb 同步及未来 `clangd` LSP 桥接 |
| **`ssh-exec`** | 每次操作以一次性无状态 SSH 命令执行（`ssh host '...'` / `tar \| ssh`） | 极简目标机、无常驻进程权限、一次性离线同步与 CI 脚本 | 零远端守护进程、实现极简；无连接复用，不适合高频交互式取消或 LSP 复用 |
| **`tcp-rpc`** | 远端运行轻量网络服务 `gcpkg serve --listen <host:port> --token <...>`，通过 TCP/HTTP2/WebSocket 提供全双工 JSON-RPC 与流式传输 | 受控内网构建农场、局域网多机协作、无 SSH 环境的容器集群或 Windows 构建节点 | 延迟最低、天然支持多 Agent 并发连接与持久任务队列；需管理端口开放与鉴权 Token/TLS |

无论底层选用哪种范式，上层语义完全一致：`probe`、`sync_runtime`、`sync_ports`、`install`、`build`、`cancel`、`compdb`、`migrate_info`、`flash`、`monitor`。

---

## 2. 远程 Store 构建位置策略与运行时部署

当 Store 或构建目标指向远端地址（如 `ssh://user@host[:port]/path` 或 `rpc://host:port/path`）时，构建位置与 `gcpkg` 本体同步策略完全可配置。

### 2.1 构建位置策略（`remote.build_where` / `--build-where`）

| 取值 | 行为 | 典型场景 |
| --- | --- | --- |
| **`auto`（默认）** | 经单次快速探测（OS/Arch、CPU 核数、编译器可用性、远端 `gcpkg` 状态、包作用域）自动决策 | 通用开发默认零心智负担 |
| **`remote`** | 强制在远端主机原地编译与安装 | 本机为羸弱笔记本/Agent 沙箱，远端为多核强力服务器或目标架构主机 |
| **`local`** | 强制在本机（或交叉编译）构建 -> 重写文本前缀 + `patchelf` -> 流式推送至远端 Store | 远端为无编译器、断网、资源受限的生产机/容器/嵌入式 Linux |

**`auto` 默认决策规则：**
1. **优先选择 `remote`**（前提：远端具备编译器或可自举 `llvm`）：
   - 远端与本机 OS/Arch ABI 不一致；
   - 本次安装包含 `scope = "system"` 的包（必须在目标宿主机原地执行）；
   - 远端 CPU 核数 `>=` 本机核数，或远端已部署 `gcpkg` 运行时。
2. **自动回退 `local`**（前提：本机可原生或交叉产出目标 ABI）：
   - 远端无编译器（如极简 Docker / 生产机 / 无编译工具链的嵌入式 Linux）；
   - 远端不可访问外部源码网络（进阶模式下亦支持：本机下载源码缓存推至远端 `<store>/cache/` 后由远端离线编译）。

### 2.2 远端 `gcpkg` 本体与 Port 同步控制

| 配置项 / 参数 | 可选值 | 说明 |
| --- | --- | --- |
| `--sync-gcpkg` / `remote.sync_gcpkg` | `auto`（默认）\| `always` \| `never` | 控制是否将自包含 `gcpkg` 运行时（`bin/gcpkg` + `lib/gcpkg/*.so` + `$ORIGIN/../lib/gcpkg` RPATH + `share/gcpkg/lua`）拷贝至远端；`auto` 仅在缺失或版本摘要不一致时增量同步 |
| `--remote-gcpkg` / `remote.gcpkg_dir` | 绝对路径（默认 `<remote-store>`） | 指定远端部署 `gcpkg` 本体的独立目录（如 `/opt/gcpkg-runtime`），与包 Store 解耦 |
| `--sync-ports` / `remote.sync_ports` | `minimal`（默认）\| `full` \| `never` | `minimal` 仅同步本次构建依赖闭包涉及的 port 定义；`full` 同步完整注册表 |

### 2.3 配置示例（`config.yaml` / `gcpkg.yaml`）

```yaml
remote:
  store: ssh://dev@build-server:22/srv/gcpkgstore
  transport: ssh-stdio        # ssh-stdio | ssh-exec | tcp-rpc
  build_where: auto           # auto | remote | local
  sync_gcpkg: auto            # auto | always | never
  gcpkg_dir: /opt/gcpkg-runtime
  sync_ports: minimal         # minimal | full | never
  ssh_key: ~/.ssh/id_ed25519
```

---

## 3. 嵌入式与无编译器目标设备治理

嵌入式设备与普通服务器有本质差异。`gcpkg` 按设备能力将嵌入式目标清晰划分为两层，避免强行套用同一种部署模型：

### 3.1 第一层：嵌入式 Linux / SBC（有操作系统与文件系统，但通常无编译器）

典型设备：Raspberry Pi、Jetson、RK3588、OpenWrt、Buildroot/Yocto 设备、Android 设备。

- **构建范式**：在宿主机或强力构建机执行交叉编译（`--target=aarch64-linux-gnu --sysroot=...`），`build_where = local`（或委托给远程强力交叉编译服务器），完成前缀重写与 `patchelf`。
- **部署传输后端**：
  - 有网络（以太网 / Wi-Fi / USB Gadget RNDIS/ECM 虚拟网卡）：直接走 `ssh-stdio` 或 `ssh-exec`；
  - USB 调试口（Android / 部分 Linux 板卡）：通过 Store 管理的 `adb` port 走 `adb push` / `adb shell`。

### 3.2 第二层：裸机 / RTOS MCU（无操作系统、无文件系统、无编译器）

典型设备：STM32、ESP32、nRF52/53、RP2040/RP2350、RISC-V MCU、i.MX RT（运行裸机或 FreeRTOS / Zephyr / RT-Thread）。

此类设备上**不存在 Store 目录**，也不在设备上运行 `gcpkg`。治理边界分为四个标准阶段：

```text
[1. Host/Remote 交叉构建] -> [2. 烧录 Flash] -> [3. 串口/RTT 监控] -> [4. 无头调试]
   store 内交叉工具链+HAL       可插拔烧录适配器      结构化日志回传 Agent    GDB/LLDB MI/DAP
```

#### 阶段 1：确定性交叉构建与代码智能
- 交叉编译器（`llvm` / `arm-none-eabi` / `riscv-none-elf`）、链接脚本与 MCU HAL/RTOS 库全部以原子 port 形式纳入 Store；
- 构建产物为标准固件镜像（`.elf` / `.bin` / `.hex` / `.uf2`）+ 精确包含目标 `-target` / `--sysroot` / 宏定义的 `compile_commands.json`（供 Agent 侧 `clangd` 精准分析）。

#### 阶段 2：烧录与硬件协议抽象（不膨胀 `gcpkg` 本体）
`gcpkg` 的极简 C++ 内核**不内置**任何 USB/JTAG/SWD/I2C 底层驱动，而是定义声明式 `target.flash` 接口，由 **Store 内管理的标准工具 port** 提供具体物理协议适配：

| 物理通道 / 协议 | 典型用途 | Store 管理的工具 Port | `scope` 说明 |
| --- | --- | --- | --- |
| **USB -> SWD / JTAG 调试探针** | STM32 / nRF / ARM / RISC-V 通用烧录、复位、单步调试与 RTT 日志 | `openocd`、`probe-rs`、`pyocd`、`stlink`（以及外部 SDK `jlink`） | 工具本身 `store`；宿主机 USB udev 规则标记 `system` |
| **USB Bootloader（DFU / UF2 / Fastboot）** | 免调试器直接经 USB 烧录芯片内置 Bootloader | `dfu-util`（STM32 DFU）、`picotool`（RP2040 UF2）、`bossac`、`fastboot` | 同上 |
| **USB-UART / 串口 Bootloader** | ESP32 / ESP8266 / AVR / STM32 串口下载 | `esptool`、`stm32flash`、`avrdude` | 同上 |
| **板级外设总线（SPI / I2C / CAN）** | 注：I2C/SPI/CAN 通常是板内 MCU 与传感器/存储芯片间的通信总线，而非首选主机直连烧录口；但针对外部 SPI NOR/NAND Flash、BIOS 或 I2C EEPROM 编程器场景，可统一接入 | `flashrom`、`ch341prog`、`libftdi` | 同上 |

> **系统权限边界治理**：USB 烧录器在 Linux 上依赖 `/etc/udev/rules.d/` 权限规则，Windows 上依赖 WinUSB/Zadig 驱动。这部分宿主机配置在 `gcpkg` 中严格归类为 **`scope = "system"`**，跨机迁移时由 `REINSTALL_SYSTEM_PORTS.txt` 明确提示重装，而工具链、SDK 与烧录工具本体保持 `scope = "store"` 可迁移。

#### 阶段 3 & 4：面向 Agent 的闭环验证（`flash` -> `monitor` -> `debug`）
在项目 `gcpkg.yaml` 中声明目标板卡与烧录/监控描述后，Agent 即可无头完成端到端硬件闭环：

```yaml
targets:
  stm32f4-dev:
    triple: thumbv7em-none-eabihf
    flash:
      backend: probe-rs        # openocd | probe-rs | dfu-util | esptool | uf2 | flashrom | adb
      chip: STM32F407VGTx
      protocol: swd
    monitor:
      backend: rtt             # serial | rtt
      port: /dev/ttyUSB0
      baud: 115200
```

```bash
# 1. 交叉编译固件 + 生成 compile_commands.json
gcpkg build --target-profile=stm32f4-dev

# 2. 一键烧录并复位（也可通过远程带硬件板卡的 lab 服务器转发执行！）
gcpkg flash --target-profile=stm32f4-dev

# 3. 无头捕获串口/RTT 启动日志，供 Agent 自动判定通过或定位 HardFault
gcpkg monitor --target-profile=stm32f4-dev --until="SELFTEST_OK" --timeout=15s

# 4. 启动无头 GDB/LLDB 调试会话（支持通过 SSH 隧道连接到插着开发板的远端实验室主机）
gcpkg debug --target-profile=stm32f4-dev
```

#### 远程硬件实验室（Remote HIL）组合能力
由于 `transport` 与 `flash`/`monitor` 正交解耦，当开发板插在远端实验室主机 B 上、而 Agent 运行在云端或笔记本 A 上时，两者自然组合：**在强力构建机交叉编译 -> 通过 `ssh-stdio`/`tcp-rpc` 传输 `.elf` 到连接开发板的宿主 B -> 在 B 上调用 `probe-rs`/`openocd` 烧录并将 RTT/串口日志实时流回 Agent**。
