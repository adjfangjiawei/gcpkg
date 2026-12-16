# Port 原子化尺度与第三方库唯一归属宪法（Atomic Granularity Standard）

> **状态**：`gcpkg` 仓库永久强制性工程规范（与 `architecture_refactor_plan.md` §7.0–§7.3、`docs/REQUIREMENTS_AND_PRINCIPLES.md` 红线 6 及 `docs/ENGINEERING_AUDIT_STANDARD.md` 同步生效）。
> **当前执行策略与进度台账（2026-12-16 更新）**：
> - **已完成原子化**：仅 `ports/curl`（代码行级原子化已完成，但 `examples/` 未补齐，目前仅留 `ports/curl/splay/examples/timescale-timer` 1 个示例）。
> - **未完成原子化**：除 `ports/curl` 以外的**其余所有 Port 均尚未完成本规范要求的代码行级原子化**。
> - **推进节奏（按需原子化 + Example 暂缓）**：不再停下来提前批量重拆全仓未用到的 Port；以后**每实际用到一个 Port/原子时顺手按本规范完成其原子化**；`examples/` 编写列为最低优先级并**当前暂缓**（未经用户明确同意不私自新建）。
> **适用范围**：全仓**所有** `ports/` 与 `sys-ports/`（无任何大小包豁免）。
> **最高公理**：
> 1. **具体原子化的标准必须以库代码实现的功能为准，绝对不能以“模块”为单位，也绝对不能以“文件名称”作为原子化标准——原子化审查与切分的标准必须落到每一行库的具体代码，且必须同时守住“防过粗”与“防过碎”两条底线：既禁止混杂多个独立功能，也严禁把完整语义单元打碎成没有独立语义、单个节点无法单独使用的碎渣！**
> 2. **不属于本 Port（或不属于当前原子）引用的第三方库，绝对只能放在它唯一应该归属的顶级 Port 与真正引用它的精确原子上，严禁任何私藏、越权或乱放。**
> 3. **每个独立有用的原子必须做好可用解耦 Patch，并亲手逐个编写一个 ≥500 行真正干活、功能绝不雷同、真正解决实际问题的独立软件 Example（严禁批量生成/占位/复制粘贴），并在 `features.yaml` 中说明其功能以支持 `gcpkg examples` 按功能检索；若某原子实在无独立软用，应果断干掉或合并回宿主语义原子，不能干掉者须显式说明原因。**

---

## 1. 第一性原理：代码行级功能归属公理（Line-Level Functional Attribution）

### 1.1 为什么“按模块”与“按文件名”都是错的
上游项目的目录结构、模块划分（如 `common/`、`entropy/`、`decompress/`、`containers/`）和 `.c`/`.cpp` 文件拆分，只是上游作者的物理排版习惯，**绝不等于真实的功能原子边界**：

- **按模块划分（严重错误）**：把上游目录或子模块整体打包（如把 `zstd` 的 `lib/decompress/` 打包成 `decompress`、把 `lib/common/` + `lib/compress/` 的熵编码打包成 `entropy`、把 `curl` 的 `cfilters`/`containers`/`proxy`/`vtls` 打包成模块）——直接吞并了大量独立功能点（如 `zstd` 的 `hist`、`ddict`、`huf-decompress`、`fse-compress`、`fse-decompress`、`huf-compress`），**完全不合格**！
- **按文件名称机械划界（同样错误）**：以为“1 个 `.c` 文件 = 1 个原子”同样是偷懒！因为：
  1. **单文件内藏多个独立功能（必须逐行审读并用源码 Patch 拆开！）**：
     - 例如 `xxhash.c`（1 个文件）内部用代码行同时实现了 `XXH32`、`XXH64`、`XXH3`/`XXH128` 三个独立算法；
     - 例如 `patchelf.cc`（1 个文件 ~2,500 行）内部同时实现了 ELF 解析、段重排、Interpreter 修改、SONAME 修改、NEEDED 修改、RPATH 修改、符号版本修改等独立功能；
     - 例如 `bzlib.c`（1 个文件）内部同时实现了压缩流控制、解压流控制、`FILE*` 缓冲流（`BZ2_bzRead`/`BZ2_bzWrite`）与内存一次性编解码（`BZ2_bzBuffToBuff*`）；
     - 例如 `zstd_compress.c`（1 个文件数千行）内部同时包含压缩参数管理、`CCtx` 帧压缩状态机、`CDict` 压缩字典构建与加载、序列级压缩接口等多个独立功能段；
     - 例如 `zstd_decompress.c`（1 个文件）内部包含帧头解析、单次/流式解压状态机与校验；
     - **凡是逐行审读代码后发现同一个文件里承载了多个可独立功能点，必须按具体代码行/函数边界通过 §7.0.4 声明式版本化 Patch 拆分成独立原子，绝不能因“它在同一个文件里”就糊成一个原子！**
  2. **跨文件共同实现同一不可分功能**：
     - 例如 `huf_decompress.c` 与 `huf_decompress_amd64.S` 的每一行代码共同且仅实现“Huffman 解压”这一个功能点（后者只是 x86_64 汇编实现，必须用 `when: { arch: "x86_64", os: { not: "windows" } }` 门控）；
     - 例如 `subprocess-posix.cc` 与 `subprocess-win32.cc` 分别实现同一“子进程执行”功能在不同 OS 上的代码；
     - **判断它们是否同属一个原子，依据不是文件名，而是逐行审读后的功能语义归属！**

### 1.2 四条可执行硬判据（设计前与审查时逐条必过）

| # | 硬判据 | 合格标准（PASS） | 违规红牌（FAIL — 必须重拆） |
| :-: | :--- | :--- | :--- |
| **G1** | **逐行代码功能审查（禁止按模块/按文件名拍脑袋）** | 拆解前必须通读锁定版本上游真实源码的函数、结构体、静态表与 `#ifdef` 分支，**逐段/逐行明确每一行代码实现的是哪一个具体功能**；以**最小不可再分的单一功能语义**划定原子边界 | 只看目录名/模块名打包（如 `entropy`/`decompress`/`dictbuilder`/`containers`/`schemas`）；或只看文件名列表机械“1 文件 = 1 原子”而不读文件内部代码 |
| **G2** | **单概念一秒判死刑检验（One-Concept Test）** | 原子的名字、代码范围与 `description` 只对应**一个精准单一功能概念**（如 `hist`、`ddict`、`huf-decompress`、`fse-compress`、`blocksort`、`rand`、`parsedate`、`graphviz`），且问“它里面的代码还能不能再拆出另一个独立功能？”的答案必须为**否** | 名称或描述出现 **`A & B`、`A and B`、`A, B, C`、`v01-v04`、`*-misc`、`*-other`、`*-all`、`*-1/-2`**，或一个原子内部代码行同时承载 2 个及以上可独立命名/独立复用的功能 |
| **G3** | **代码耦合必用声明式源码 Patch 解耦（§7.0.4）** | 当上游把多个功能写在同一文件、或在分发器/注册表中硬引用所有可选功能、或把平台宏与功能开关混死时，**必须按代码行边界编写版本化声明式 Patch**（`atomic.patch_file_anchors`）精确拆解，0 重复符号、对外 ABI 100% 等价、锚点漂移硬报 `E_PATCH_APPLY_FAILED` | 以“上游写在一个文件里拆不开”或“上游内部函数互相引用”为借口保留粗大原子 |
| **G4** | **100% 代码覆盖守恒 + 真机 `gcpkg install` 编译实证** | 上游锁定版本面向目标平台的**全部必需代码行 100%** 归属到唯一真实功能原子（+ 极薄组装胶水），0 抽样丢弃、0 重复编译、0 未渲染 `.h.in` 假头文件、0 无 `when:` 混编跨架构汇编，且**必须通过真实 `gcpkg install` 全量编译链接 + 真实 API/CLI 运行断言** | 抽样挑几个文件丢弃其余代码；直接拷贝含 `@VERSION@`/`#undef` 的 `.h.in`；只过假 `formal_install` 而不做真机编译链接实证 |
| **G5** | **防过碎与单节点独立可用性（Anti-Over-Fragmentation）** | 每个对外保留的原子必须具备**清晰独立的语义与独立可用价值**；若上游缺少独立公开头或存在符号前缀耦合（如 `curlx_*` vs `Curl_*`），**必须做好 §7.0.4 解耦 Patch** 使其作为单独原子即可被外部软件直接 `#include` 与链接使用 | 把紧耦合全局状态的内部碎片机械拆成单个无法独立使用的孤立节点（如 `cli-bname`/`cli-sleep`/`cli-strdup`、46 行私有辅助 `fileinfo.c`）；只为薄组装服务却不做可用性审查与去碎 |
| **G6** | **亲手编写 ≥500 行非雷同真实软件 Example + 功能元数据索引** | 每个独立有用的原子必须**亲手逐个编写**一个 **≥500 行真正干活的代码**的独立小软件（功能绝不雷同、真正用到本原子、绝非调一下 API 打印 OK、绝不批量生成或复制粘贴），并在 `features.yaml` 中写明 `examples:` 功能描述供 `gcpkg examples <功能>` 检索；**实在无独立软用的原子不硬写，果断干掉/归并，确不可干掉者在 `features.yaml` 写明 `no_example_reason`** | 批量脚本生成模板 example；少于 500 行或注释注水/占位；多个原子 example 功能雷同；硬凑无意义 example 掩盖过度拆分 |

> [!CAUTION]
> **彻底废除三大懒人借口**：
> 1. **禁止“按模块划分”**：如 `entropy`、`decompress`、`compress-core`、`dictbuilder`、`containers`、`cfilters`、`schemas`、`xpath`、`tables`、`gzio`、`build-engine`；
> 2. **禁止“按文件名划分”**：既不能把多个独立功能的 `.c` 凑在一起，也不能看到 1 个几千行混装多功能的 `.c`/`.cpp`（如 `xxhash.c`、`patchelf.cc`、`zstd_compress.c`、`bzlib.c`）就只凭文件名当成一个原子不审代码；
> 3. **禁止“≤5 文件就合桶”与“1 文件机械切碎”两个极端**：“不执着于绝对文件数”意味着**一切服从每一行代码的真实独立功能语义边界**——两段互不相关的独立功能即便各只有 50 行代码也必须拆开；一段不可分割的单一功能即便横跨主 C 文件 + 架构汇编文件或紧耦合的 CLI 内部状态机（如 `curl` CLI 的 `src/tool_*.c`）也属于同 1 个内聚语义原子，**严禁机械切碎成没有独立软用的碎片**！

---

## 1.3 真实工程软件 `examples/` 规范与 `gcpkg examples` 按功能检索契约

1. **禁止充数、禁止批量生成、禁止复制粘贴、禁止空壳占位**：
   - **严禁出现任何充数的 example**；每个独立有用的原子的示例都必须**亲手逐个编写**，严禁编写脚本批量吐出同质化示例或拷贝模板改名；
   - **优先挑选本身具有高内在复杂度的单一原子功能点**（以 ~500 行扎实核心代码为深度参考，但 **500 行不是硬性凑数下限**——绝不允许为了凑 500 行堆砌多步骤功能、搭外部环境壳或用空行/注释/常量表注水），且**任意两个原子的 example 功能绝不能雷同**；
   - **独立 Workspace Project 定位 + 强引用本原子 + 项目核心理念就是复用（严禁重复造轮子！）**：
     - > [!IMPORTANT]
       > **核心理念红线**：**`gcpkg` 整个项目的工程理念就是复用！** 写 example 时**凡能直接引用第三方 Port 实现的功能，绝对禁止自己重复造轮子**（严禁手写 `for (int i = 1; i < argc; ++i)` 命令行解析、手写 `json_escape`/字符串拼 JSON、手写 `std::setw`/`snprintf` 排版、手写 XML/YAML/CSV/正则解析器等重复轮子——否则满屏重复轮子直接与 `gcpkg` 的工程理念背道而驰！）。
     - 每个 example **本质上是一个独立的 workspace project**，**完全不影响 port 本身**（零改动 port 依赖、构建与指纹），专注于真实演示本 port 的核心能力；它必须**真实链接并核心使用该原子**（倒逼原子的独立公开头与 §7.0.4 解耦 Patch 做到位）；
     - **标准复用栈与生态组合**：优先复用 `ports/cli11--cliutils`（`CLI::App` 命令行与子命令）、`ports/nlohmann-json--nlohmann`（JSON 编解码）、`ports/fmt--fmtlib`（现代格式化与表格报告）、`ports/libxml2--gnome`（XML 解析）、`ports/xxhash--cyan4973` / `ports/zlib--madler` / `ports/zstd--facebook` / `ports/libb2--blake2` / `boost` / `abseil` / `folly` 及其他独立原子 Port（其他第三方依赖仅声明在 example 自身的 `gcpkg.yaml` 及 `features.yaml` 的 `examples[].uses` 中，与原子 `features.yaml` 构建/消费依赖完全隔离！）；
     - **写完 example 强制“去轮子复审”**：每写完一个 example 必须完整回看一遍源码，排查是否有任何通用子功能可直接引用第三方 Port 替代，有则立刻替换，确保 ≥500 行有效代码全部是真正解决领域问题的实干代码。
4. **好 Example 的十条黄金铁律（What Makes a GOOD Example — 永久封死充数、造轮子与单一形态）**：
   1. **✅ 产品经理与真实用户视角——先想清楚“谁在用、解决哪一件具体烦心事”，严禁开发者自嗨与生造假工具**：写 example 前**必须站在产品经理或最终使用者的视角**，而不是站在“给这个底层 C 函数找个借口调用”的开发者视角！一个合格的 example 必须能用**一句普通人一秒听懂的大白话**说清“给谁用、解决哪一件具体痛点”（例如：*“把一篇网页文章去广告存成干净 Markdown 并把配图存到本地”*、*“把几个跨时区同事的日程合在一起找出下周大家都有空的开会时间”*、*“把一文件夹 PNG 小图标裁白边拼成雪碧图并生成内联 CSS”*）。**严禁**写出一堆连人话都读不通的开发者黑话堆砌，**严禁**生造无人使用的“XX Auditor / Linter / Inspector / Simulator”，也**严禁**复刻现成通用开源工具（如极简 Certbot/Nginx/restic）或重造已有单一算法库。
   2. **✅ 全方位复用——生态三方 Port 与同大 Port 兄弟原子统统直接引用**：不仅网络/HTTP/DOM/DB/JSON/配置/日志必须复用生态 Port，连 Base64URL 解码（`abseil`/`libsodium`）、字符串（`abseil/strings`）、时间（`abseil/time`）、字节序（`boost/endian`）、图算法（`boost/graph`）、分位数（`folly`）、公后缀（`libpsl`）、常量时间比对（`libsodium`）、X.509（`openssl/crypto`）、MIME 识别（`file/libmagic`）、高级数据库封装（`sqlite_orm`）及**同家族其他独立原子**都**必须直接引用，绝不手写**！写示例阶段允许直接声明规范目标 Port，后续由 `gcpkg` 依赖图一次性查出待闭环三方依赖。
   3. **✅ 100% 纯核心业务代码——严禁 `run_self_test()`、严禁外围脚手架/CRUD 路由/底层绑定样板注水**：`src/` 下每一行代码都必须直接承载核心问题本身的真实算法、协议流转或领域逻辑！**绝对禁止**以任何形式注水凑行数：
      - 禁止 `run_self_test()`、`--self-test`、`selftest` 与硬编码假测试 fixture；
      - 禁止为了撑长度而堆砌 `/healthz`、`/metrics`、手写 Prometheus 文本、无关 REST CRUD 路由（如 `/v1/audit/recent`）；
      - **禁止大量代码用来造外部环境壳子**（绝不能写两三百行 HTTP 壳、数据库壳、文件遍历壳或仿真环境去包裹一百行核心逻辑；主体代码必须几乎全部沉淀在该原子功能点核心逻辑本身！）；
      - 禁止大段原生 `sqlite3_prepare_v2`/`sqlite3_bind_*` 样板或十几行重复的 `if (root["x"]) c.x = ...` 配置赋值（该用 `sqlite_orm` 或 `nlohmann::json` 一行反序列化就直接用！）；
      若某极小单函数原语本身撑不起一款真正实用的独立软件，必须诚实写 `no_example_reason`，绝不套壳硬凑。
   4. **✅ 软件形态与业务领域必须全面多样化——严禁全是命令行工具、严禁清一色安全审计单一文化**：同一 Port 家族乃至全仓的 examples 必须广泛覆盖多样化的真实软件形态与业务场景：
      - **后端服务 / 微服务 / 网关中间件 / 代理守护进程**（如基于 `cpp-httplib` / `Boost.Beast` / `drogon` / `grpc` 的真实 HTTP/gRPC 服务端、Webhook 网关、反向代理中间件、定时调度 Daemon）；
      - **桌面 GUI 客户端（仅在 GUI/图形类 Port 或强视觉场景下使用）**：非 GUI 类的纯网络/压缩/密码学/数据底层 Port **尽量不要硬写重型 GUI 窗口程序**（避免引入无关窗口事件循环与渲染样板），优先选用后端服务、客户端无 UI 核心引擎、数据管线、LSP 与守护进程等最贴合该 Port 真实生产落地位置的软件形态；
      - **移动端跨平台 C++ 核心引擎 / SDK（iOS/Android App Core）**（如离线优先同步引擎、弱网重连队列、本地加密状态机与缓存内核）；
      - **数据处理 / ETL / 流式计算 / 索引构建管线**（如基于 `sqlite3` / `duckdb` / `arrow` / `zstd` 的日志清洗入库、数据去重分片、特征提取与批流处理）；
      - **开发者工具 / IDE Language Server (LSP) / 压测引擎 / 嵌入式与物联网采集器** 等；
      **严禁**把所有 example 都写成同一种“读文件打印报告”的 CLI 工具或全挤在同一领域！
   5. **✅ 极简入口、选项越少越好——严禁堆砌命令行参数凑篇幅与低价值体力活**：**尽量选项要少，不要有太多功能，不要用一堆命令行参数/子命令凑篇幅**！典型极差反例：`app.add_option("--policy")` + `--diff` + `--inventory` + `--target` + `--compact` + `--json` + `--self-test` 堆满七八个开关把工具变成繁琐低效的杂烩壳子！同样严禁 `for (int i=1; i<argc; ++i)`、手动 JSON 拼装、重复 getter/setter 或展开的标志位循环。优先**无参/单配置文件启动的服务、GUI/TUI 应用、移动核心引擎或数据管线**（如 `./server config.yaml`、`./app`）；即使确需 CLI，参数数量严格控制在 **≤ 2–3 个**；代码紧凑现代（优先 C++20 `std::ranges::*`、`std::span`、`NLOHMANN_DEFINE_TYPE_NON_INTRUSIVE`），让 ≥500 行几乎全部承载核心协议流转、状态机、并发调度、数据持久化或交互界面逻辑。
   6. **✅ 严格“原子功能点”与强制写前自我三刀审查——对使用者而言完全不可感知内部可分（如“正则匹配”“定时”）**：**什么叫原子功能点？就是站在最终使用者视角，它是一个不可再分的单一概念（黄金参照：“正则匹配”），使用者根本意识不到它内部还能再拆成几个独立功能或步骤**！写每一个 example 之前**必须自行严格完成三刀审查（绝不依赖用户提醒）**：
      - **第一刀（不可分审查）**：能否被使用者拆成“动作 1 + 动作 2 + 动作 3”（如“接受流量 + 限速 + 转发”或“定时 + 角色状态 + 持续跳字”）？能拆即不合格，立即重选！
      - **第二刀（零环境壳审查）**：有没有大量代码在搭外部环境（HTTP 壳/DB 壳/文件遍历壳/假仿真环境）？有即砍掉！
      - **第三刀（零轮子审查）**：是不是复刻现成通用开源工具（如 `aria2`/`Certbot`/`Nginx`/`lychee`）或成熟通用库已有能力（如重复造 **ICU** 的 CLDR 复数/本地化轮子、或手写三方库已有的小函数）？是即重选！
      - **先审后写铁律**：编写任何新 example 前必须先向用户清楚呈报**（1）实现了什么功能、（2）潜在的使用场景、（3）具体怎么实现的**并做三刀防轮子自查，**未经用户明确同意，严禁私自新建 example 代码**！
      如果某个底层小原子本身撑不起一个严格单一且有独立价值的原子功能点，必须诚实记录 `no_example_reason` 而绝不强行拼凑！
   7. **✅ 真实外部 I/O 与持久化落地——拒绝“空气模拟”与内存假动作**：服务端真正绑定 Socket/处理真实请求；数据管线真正读写磁盘流/SQLite/文件并落盘；GUI/TUI 真正渲染交互组件与响应事件；移动端核心真正维护持久化队列与状态恢复——绝不只在内存里捏造几条假数据打印完就退出！
   8. **✅ 目标原子必须居于架构核心——严禁“挂羊头卖狗肉”**：该软件必须以目标原子为不可替代的核心引擎之一，深度运用其关键 API；**严禁**写一个 500 行无关软件只在角落里象征性调一次目标原子函数。
   9. **✅ 零无关噪音——严禁跨平台兼容胶水、信号处理样板与任何 Mock/假数据**：**不要**在示例源码中处理跨平台复杂性/兼容性（禁止 `#ifdef _WIN32`/`#ifdef __APPLE__` 等条件编译胶水，底层跨平台已由引用的三方库承担）、**不要**写 `sigaction`/`std::signal`/`SetConsoleCtrlHandler` 等信号处理代码、**不要**写任何 `mock` 数据或内置假数据生成器（如 `make_mock_*`/`sample_*`）——除直接实现软件核心功能之外的一切非核心样板一律禁止！500+ 行软件鼓励按职责拆分为清晰多文件（`src/main.cpp` + `src/engine.{hpp,cpp}` / `src/server.{hpp,cpp}` / `src/storage.{hpp,cpp}` / `src/ui.{hpp,cpp}`），严格 RAII 释放 C 原子句柄，严禁触碰 `/tmp`、`/var/tmp`、`/root/.cache`。
   10. **✅ 强制五项终审与独立 Workspace 依赖同步**：写完每个 example 必须通读全部源码做五项核查——① 零可引三方库替代的手写轮子；② 零 `run_self_test`/假数据/Mock/堆砌命令行选项；③ 零跨平台 `#ifdef`/信号处理等非核心杂项代码；④ 软件形态与领域不与其他示例雷同；⑤ 真实实用、无拼凑缝合；并确保 `gcpkg.yaml`、`build.lua`、`CMakeLists.txt`、`Makefile` 与父原子 `features.yaml` 的依赖列表 100% 同步。
2. **逆向去碎法则（无独立软用即淘汰/归并）**：
   - 凡发现某原子**实在没有什么独立软用**（根本无法围绕它写出一个有实际意义的独立软件），**绝不硬写假 example**，立即审视：**应当干掉该无用碎片或合并回它唯一服务的语义原子/薄组装胶水**；若经严格技术评估确实不能干掉（例如 L0 `config` 纯头文件层、或薄组装必需的不可剥离内部胶水/纯平台层），必须在 `features.yaml` 中显式声明 `no_example_reason: "<清晰工程说明>"`。
3. **`features.yaml` 强制声明 Example 功能元数据 + `gcpkg examples` 按功能查询**：
   - 原子 `features.yaml` 必须完整声明以下三要素（供 `gcpkg examples` 按功能、使用场景与实现方式直接检索）：
     ```yaml
     examples:
       - id: "<unique-id>"
         path: "examples/<dir>"
         title: "<软件名称>"
         description: "<清晰说明实现了什么功能>"
         use_cases:
           - "<潜在的使用场景 1>"
           - "<潜在的使用场景 2>"
         implementation: "<具体怎么实现的：核心数据结构/算法、如何调用本原子与复用的其他三方库>"
         tags: ["<功能标签1>", "<功能标签2>"]
         uses: ["<可选: example 组合使用的其他第三方 port>"]
         min_loc: 500
     ```
     （或声明 `no_example_reason: "<为何不能干掉且不适合独立写示例>"`）。
   - `gcpkg` 提供微内核元数据索引命令 **`gcpkg examples [query...]`**（支持 `--tag`、`--port`、`--missing`、`--json`），根据功能描述与标签直接检索全仓所有真实软件示例。

---

## 2. 第三方库严格单一归属与“零乱放”铁律

> **铁律原文**：**不属于这个 Port 引用的第三方库，只能放在它唯一应该归属的 Port，绝对不能乱放。**

本铁律包含两条不可违背的硬约束，缺一不可：

### 2.1 约束 1 — 严禁私藏、内嵌或越权包装任何第三方库（Zero Vendoring / Zero Squatting）
- 任何独立上游项目/第三方库，**全仓有且仅有一个权威顶级归属 Port**（`ports/<pkg>--<owner>`）：
  - `xxHash` → 唯一归属 `ports/xxhash--cyan4973`（**严禁**在 `zstd`、`lz4`、`7zip`、`libarchive`、`llvm-project` 中编译 vendored `xxhash.c`/`Xxh64.c`）；
  - `BLAKE2` → 唯一归属 `ports/libb2--blake2`（**严禁**在 `7zip`、`libarchive` 中编译 vendored `Blake2s.c`/`archive_blake2*_ref.c`）；
  - `libdivsufsort` → 独立后缀数组排序算法库，唯一归属 `ports/libdivsufsort--y-256`（**严禁**在 `zstd` 中私藏 `lib/dictBuilder/divsufsort.c`）；
  - `zlib` / `zstd` / `bzip2` / `xz` / `brotli` / `openssl` / `cpp-httplib` / `grpc` / `protobuf` / `z3` / `blake3` / `binutils` 等 → 各自唯一归属其独立顶级 `ports/<lib>--<owner>`（**严禁**在消费方内私藏源码或设越权假子包如 `gcc--gnu/binutils-wrap`）。
- 消费方上游源码包夹带 vendored 第三方代码时：**必须逐行确认边界、从消费方彻底剔除**，并通过 §7.0.4 声明式 Patch 改写 `#include`/桥接为链接归属顶级 Port 的**最小精确功能原子**。

### 2.2 约束 2 — 严禁把第三方依赖边乱挂到不引用它的原子、L0 `config` 或其他 Port（Zero Misplaced Dependencies）
- **代码行级精确挂载原则**：
  - 只有当某原子的**实际代码行中真正 `#include` 该第三方头文件或调用该第三方符号**时，该原子（及直接组装它的薄组装层）才允许声明对应第三方依赖；
  - 且必须链接对方**最小精确功能原子**而非整个伞包：
    - ✅ 正确：仅在代码中真正调用 `XXH64` 的 `zstd` 原子上声明 `ports/xxhash--cyan4973/xxh64`；`zstd/hist`、`zstd/fse-compress`、`zstd/huf-decompress`、`zstd/headers` **零 `xxhash` 依赖**！
    - ✅ 正确：仅在 `curl/vtls-openssl`（及 `curl/rand[openssl]`）上声明 `ports/openssl/*`；`curl/vtls-mbedtls` 仅声明 `ports/mbedtls--mbed-tls`；`curl/parsedate`、`curl/cookie`、`curl/proto-file` **零 TLS 依赖**！
    - ✅ 正确：仅在代码中真正 `#include` 对应三方头的精确原子挂对应依赖（如 `curl/cookie[psl]` → `libpsl`、`curl/urlapi[idn]` → `libidn2`、`curl/encoding[zlib]` → `zlib`、`curl/encoding[zstd]` → `zstd`、`llvm-project/clang-tools-extra/clangd[remote]` → `grpc`/`protobuf`、`llvm/http`/`llvm/debuginfod` → `cpp-httplib`）；
    - ❌ 禁止：在 L0 `config`/`headers` 里挂可选第三方依赖；
    - ❌ 禁止：在不调用该第三方库的原子或无关 Port 上乱挂第三方依赖！

---

## 3. 代码驱动的正反解剖标杆（实操参照）

### 3.1 标杆一：`ports/zstd--facebook`（基于 `zstd-1.5.7` 逐文件逐代码审查）

#### ❌ 典型不合格拆法（按模块粗暴合桶 — 严禁再犯）
- 按目录/模块把 `hist.c`、`entropy_common.c`、`fse_decompress.c`、`fse_compress.c`、`huf_compress.c` 糊成 `entropy`；
- 按目录把 `huf_decompress.c`、`zstd_ddict.c`、`zstd_decompress.c`、`zstd_decompress_block.c` 糊成 `decompress`（还漏掉 `huf_decompress_amd64.S`！）；
- 把 `zstd_compress*.c` + `zstd_preSplit.c` 糊成 `compress-core`、`zstd_fast.c`+`zstd_double_fast.c` 糊成 `compress-fast`、`zstd_lazy.c`+`zstd_ldm.c` 糊成 `compress-lazy`；
- 把 `debug`/`error`/`pool`/`threading`/`zstd_common` 糊成 `common`；
- 把 `cover`/`fastcover`/`zdict` + 第三方 `divsufsort.c` 糊成 `dictbuilder`；
- 把 `zstd_v01..v04` 糊成 `legacy-v01-v04`、`zstd_v05..v07` 糊成 `legacy-v05-v07`；
- 把 `programs/*.c` 糊成 `cli-io` + `cli-bench`。

#### ✅ 合格的代码功能点原子化蓝图（落实前还须逐行复核巨型文件内部是否含可再拆功能段！）

| 功能域 | 原子 Port | 对应真实源码（逐行代码审计后如单文件含多独立功能须进一步 Patch 拆解） | 精准第三方依赖归属 |
| :--- | :--- | :--- | :--- |
| **L0 头** | `headers` | `lib/zstd.h`, `lib/zstd_errors.h`, `lib/zdict.h` + 内部共享头 | **无** |
| **基础原语** | `debug` / `error` / `zstd-common` / `threading` / `pool` | 各自对应独立功能实现代码 | **无**（`xxhash.c` 剔除归 `ports/xxhash--cyan4973`） |
| **熵编码** | **`hist`**、`entropy-common`、`fse-decompress`、`fse-compress`、`huf-compress` | **`hist` 为独立字节频率直方图原子**；FSE/Huffman 编解码严格按算法与方向分离 | **无** |
| **解压引擎** | **`huf-decompress`**、**`ddict`**、`decompress-block`、`decompress-frame`（若逐行审查发现 `zstd_decompress.c` 内帧头解析/流式状态机可清晰解耦则进一步 Patch 拆分） | **`huf-decompress`** 含 `huf_decompress.c` + (`when: {arch: x86_64, os: {not: windows}}`) `huf_decompress_amd64.S`；**`ddict`** 独立承担解压字典功能 | 仅实际调用 `XXH64` 的 `ddict` / `decompress-frame` 精准依赖 `ports/xxhash--cyan4973/xxh64`；`huf-decompress`/`decompress-block` **零** `xxhash` 依赖 |
| **压缩引擎** | `compress-literals`、`compress-sequences`、`compress-superblock`、`compress-presplit`、`compress-fast`、`compress-double-fast`、`compress-lazy`、`compress-ldm`、`compress-opt`、`compress-frame`（逐行审计 `zstd_compress.c` 中参数/CDict/帧压缩功能边界，必要时 Patch 拆出 `cdict` 等子功能）、`compress-mt` | 每个匹配器策略、块切分阶段、多线程调度均为独立功能点 | 仅实际调用 `XXH64` 的原子（如 `compress-ldm`、`compress-frame`）精准依赖 `ports/xxhash--cyan4973/xxh64` |
| **字典训练** | `cover`、`fastcover`、`zdict` | 各自对应独立字典训练算法与封装 API | `divsufsort.c` **剔除归属独立顶级 Port `ports/libdivsufsort--y-256`**；仅 `zdict` 精准依赖之与 `xxhash/xxh64` |
| **遗留格式** | `legacy-v01` .. `legacy-v07` | 每一代历史帧协议代码独立成原子 | 仅实际调用 `XXH64` 的版本精确依赖 `xxhash/xxh64` |
| **弃用缓冲** | `zbuff-common` / `zbuff-compress` / `zbuff-decompress` | 可选独立原子，默认不污染核心 | 无 |
| **极薄组装 & CLI** | `libzstd` + 逐 CLI 功能原子（`cli-timefn`、`cli-util`、`cli-fileio`、`cli-fileio-async`、`cli-datagen`、`cli-lorem`、`cli-benchfn`、`cli-benchzstd`、`cli-dibio`、`cli-trace`、`cli`） | `libzstd` 零重编译合包原子 `.a`；`programs/*.c` 逐功能原子化（逐行审查 `fileio.c` / `zstdcli.c` 内部功能边界） | 仅 CLI 实际启用的外部压缩格式（`zlib`/`lzma`/`lz4`）作为可选 feature 挂载在真正调用它的 CLI 原子上 |

---

### 3.2 标杆二：`ports/curl` 的诚实评估（为何“相对较好，仍未完全合格”）

`ports/curl` 仅在部分单功能原子（`rand`、`parsedate`、`mprintf`、`hsts`、`altsvc`、`pingpong`、`netrc`、`cookie`、`mime`、`easy`、单协议 `proto-ftp`/`proto-file` 等）上接近正确，**但仍存在 9 处按模块/大文件粗粒度打包及违规问题，必须逐行审计源码彻底整改**：

1. `containers` 把 7 种数据结构代码打包 → 按数据结构功能点拆开；
2. `proto-http` 把 HTTP/1、HTTP/2（唯一需 `nghttp2`）、分块传输、WebSockets 打包，`proto-rtsp` 把 RTSP 与 RTMP（唯一需 `rtmpdump`）打包 → 按协议功能点拆开；
3. `cfilters` 把 20 个文件的网络/连接池/地址解析/字节序/跟踪/OS 适配代码打包 → 按具体功能点拆开；
4. `vauth-basic` 把 `cleartext`/`cram`/`hmac`/`md4`/`md5`/`sha256`/`sha512-256`/`des` 打包 → 按独立认证与内部回退哈希算法拆开；
5. `proxy` 把 HTTP/1 代理、HTTP/2 代理、HAProxy、NoProxy、SOCKS4/5 打包 → 按代理协议功能点拆开；
6. `vdns` 把同步/异步线程解析、c-ares 解析（唯一需 `c-ares`）、DoH、HTTPSRR 打包 → 拆开；
7. `vtls` 把公共 TLS 抽象与 OpenSSL/MbedTLS/WolfSSL/GnuTLS/Schannel/SecureTransport 后端混在一个原子 → **每个第三方 TLS 后端独立成原子，第三方依赖只挂在对应后端原子上**；
8. `cli` 把 ~60 个 `src/tool_*.c` 打包成单体 → 逐行审查 CLI 功能边界拆分；
9. `_common.lua` 硬编码静态表 → 外置至 `atoms.yaml`，恢复 `.lua` 零静态值铁律。

---

### 3.3 标杆三：单文件多功能也必须逐行审代码拆分（反“按文件名”偷懒示范）

| 典型单文件/小家族 | 错误做法（按模块或按文件名敷衍） | 正确做法（逐行审读代码功能边界） |
| :--- | :--- | :--- |
| **`xxhash.c`（1 文件）** | 以为只有 1 个 `.c` 就只建 1 个原子 | 逐行识别 `XXH32` / `XXH64` / `XXH3+XXH128` 边界，经声明式 Patch 拆成 `xxh32`/`xxh64`/`xxh3` + `x86dispatch` |
| **`patchelf.cc`（1 文件 ~2,500 行）** | 当成 1 个单体 Port | 逐行审查 `src/patchelf.cc` 内部 ELF 读写/段布局/RPATH/SONAME/NEEDED/Interpreter 等功能边界，能解耦的功能点通过声明式 Patch 拆分 |
| **`bzip2`（7 库 `.c` + 2 CLI）** | 把 `blocksort`+`huffman` 糊成 `huffman`、`crctable`+`randtable` 糊成 `tables`、漏 `bzip2recover` | 拆出 `crctable`、`randtable`、`blocksort`、`huffman`、`compress`、`decompress`、并逐行审读 `bzlib.c`（流式压缩/解压/`FILE*` 缓冲/内存一次性 API）与 `bzip2`/`bzip2recover` |
| **`zlib`（15 `.c`）** | 把 `deflate`/`inflate`/`gzio` 各自按模块合桶 | 逐行审读全部 15 个 `.c` 的功能点（`adler32`、`crc32`、`zutil`、`trees`、`deflate`、`compress`、`inftrees`、`inffast`、`inflate`、`infback`、`uncompr`、`gzlib`、`gzread`、`gzwrite`、`gzclose` + `libz`），检查单文件内是否还有可再拆功能段 |
| **`attr`、`libxml2`、`ninja`、`7zip`、`tar`、`pkgconf`、`llvm-project`、`gcc`、`zig`、`msvc`、`winsdk`** | 按上游目录或模块名分组 | 全部先拉取锁定版本上游源码，**逐行审读真实实现代码的功能语义**，消除一切模块级/文件名级粗桶，再经真机 `gcpkg install` 实编验收 |

---

## 4. 原子化完成定义（Definition of Done — 六道硬验收）

任意 Port 家族只有**同时满足以下全部 6 项**，才允许标记为“原子化合格”：

1. **逐行代码功能审读与 100% 源码覆盖守恒**：完成上游锁定版本真实源码的代码级功能分析（非仅看目录名/文件名），目标平台必需代码 **100%** 归属到唯一真原子或极薄组装胶水（被剥离的 vendored 第三方代码显式注明归属顶级 Port 及 Patch 锚点），0 抽样丢弃、0 重复编译。
2. **单概念自检与零粗粒度合桶**：全部原子通过 One-Concept Test，无模块级大桶、无多概念 `A & B`/`v01-v04`/`*-misc`/`*-1/-2` 伪原子、无单文件混装多独立功能未拆解现象。
3. **第三方库严格唯一归属且零乱放**：0 vendored 第三方源码；0 越权包装子包；每个第三方依赖边仅挂在代码行中真正 `#include`/调用该库的最小原子及对应最小归属原子上；L0 `config`/`headers` 零可选第三方依赖。
4. **纯声明式配置与平台门控**：所有 `.h.in`/配置头经 L0 `config` 静态渲染（无未展开 `@...@`/`#undef`）；所有架构汇编与 OS 专属代码经 `when:` 精确门控；全部 `.lua` 零静态值硬编码。
5. **真机 `gcpkg install` 实编实跑与单原子独立可用实证**：在 `F:\SoftwareDevelop\gcpkg\gcpkgtest` 独立 Store 清洁安装全部原子、薄组装库（`[static]` 与 `[shared]`）与 CLI，不仅验证聚合库，还验证每个独立可用原子可被外部程序直接消费（公开头/Patch 完备），核查 `readelf -p .comment` = `LLD`、纯相对 `$ORIGIN` RPATH、`*Config.cmake` 与 `.pc` 零绝对路径，单原子编译高效（`< 3s`）。
6. **亲手编写 ≥500 行非雷同真实软件 Example + `features.yaml` 功能元数据 + `gcpkg examples` 可查**：全部独立可用原子均配备亲手编写的 ≥500 行真实独立软件 example（功能互不雷同、实机编译运行通过、并在 `features.yaml` 声明 `examples:` 功能说明）；无独立软用碎片已清理/归并（确不可干掉的内部基础节点显式声明 `no_example_reason`）；可通过 `gcpkg examples <功能关键词>` 准确检索。
7. **零副作用形式化验证与全套 CI 门禁通过**：`gcpkg install --formal-test --all-modes --require-formal-hook --fault-matrix <port>` 与全部仓库 CI 门禁退出码 `0`。
