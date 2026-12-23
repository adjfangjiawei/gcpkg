# gcc--gnu 残余组件粒度损伤清查（⑥）

> 范式依据 `docs/ATOMIC_GRANULARITY.md`：1 文件 = 1 功能单位 = 1 原子；G1 可独立功能点 / G5 反过度拆分
> （内部实现阶段≠功能点、互调粘合体合并、生成器/工具各自 kind）。
> libbacktrace（36 原子）与 libiberty（58 原子）已达标；本文清查其余组件全部多 TU 伤面。

## 1. 损伤总表

| 组件 | kind | TU 数 | 伤情 | 处置 |
|---|---|---|---|---|
| **libcpp** | lib | 16（14 真 TU+2 生成器） | 单原子打包 16 TU | **✅ 已拆 14+2**（生成器=kind data，PROOF OK） |
| **libdecnumber** | lib | 9 真 TU（decBasic/decCommon 为内含文本） | 单原子打包 | **✅ 已拆 12 原子**（5 核+3×2 变体+4 bid 垫，PROOF OK） |
| **libcody** | lib | 8 | 单原子打包 | **✅ 已拆 8 原子**（PROOF OK） |
| **libcc1** | lib | 11 | 单原子打包 | **拆 7**（proto 核心簇+双 plugin 入口） |
| **fixincludes** | tool | 7 | 单原子打包 | **1 tool 原子=已合规**（fixincl 二进制=单功能点，G5 内部阶段不拆） |
| **c++tools** | tool | 2 | 单原子打包 | **1 tool 原子=已合规**（Makefile 实证单产物 g++-mapper-server） |
| lto-plugin | lib | 1 | 合规 | 不动 |
| gcc-common（common/） | lib | 约 120 | 单原子打包 | 逐 TU 拆（大件） |
| gcc-{diagnostics,text-art} | lib | 约 30/15 | 单原子打包 | 逐 TU 拆 |
| gcc-c-family | lib | 6 | 单原子打包 | 拆 6 |
| gcc-{c,cp,fortran,objc,objcp,lto} | tool | 数十 TU/件 | 单原子打包 | 各件内逐 TU+生成器分离 |
| gcc-{jit,analyzer,rtl-ssa,sym-exec} | lib | 数十/件 | 单原子打包 | 逐 TU 拆 |
| 运行时库族（见 §4） | lib | 35-621/件 | 单原子打包 | 逐 TU 拆（长战役） |

## 2. 子包单元定案（nm oracle 边已实证，样本位 /tmp/subpkgnm）

### libcpp（✅ 已拆 14 lib + 2 data，PROOF OK）
charset / directives / errors / expr / files / identifiers / init / lex / line-map / macro /
mkdeps / pch / symtab / traditional 各为可独立功能点（cpplib.h 逐段公共 API）；
**makeucnid.cc / makeuname2c.cc = 构建期生成器**（产出 ucnid.h/uname2c.h）→ **kind:data**（gcc-genattr 判例）。
nm 13 边冻结+跨包 14/14 边（libcpp→libiberty 单元，经 features consume_dependencies 记账）。
构建面修复：引擎 `cspec_incdirs` 认 cspec.include_subdirs（libcpp/include/ 进 include 面）；
rendered_headers also_as 增 localedir.h；SIZEOF_*/HAVE_DECL_*/HAVE_FCNTL_H=族 config 原有。
**嵌入方契约**（冒烟桩实证）：`fancy_abort`+`linemap_client_expand_location_to_spelling_point`
（线性映射客户端钩子）+`m_round_alloc_size`（linemap_init 置 reallocator 但 round 留空=必置）+
`cpp_get_deps` 惰建条件 `deps.style != DEPS_NONE`（默认 DEPS_NONE 返回 NULL）。
冒烟 include 序= config→system→internal（ENUM_BITFIELD/location_t 链）。

### libdecnumber（✅ 已拆 12 原子，PROOF OK）
Makefile 真实对象（`libdecnumber_a_OBJS`+bid `ADDITIONAL_OBJS`）为 decNumber/decContext/decimal32/decimal64/
decimal128，格式 TU 由 `$(enable_decimal_float)` 在 **dpd|bid** 两实现间择一（bid/decimalXX.c = 包含 dpd/decimalXX.c
的宏包装，API 同面 decimalXXXXX，bid 另带 __dpd64XXX 兼容垫=真变体实证）：
- **decNumber**（decNumber.c 任意精度）、**decContext**（decContext.c 上下文/舍入/异常）各 1 原子；
- **decimal32/64/128-{dpd,bid}** 各 1 原子（6 件，变体独立原子=libbacktrace 范式）；
- **bid2dpd-dpd2bid、host-ieee32/64/128** = bid 变体支持原子（4 件）；
- 顶层 decBasic/decCommon/decDouble/decQuad/decSingle/decPacked/decExcept/decRound/decLibrary **不进库**
  （内含共享文本或 legacy 件，Makefile 不编；现行族动态遍历=坏构建实证）。
装配件 `libdecnumber`（lib-assembled）保消费契约 `libs:[decnumber]`+`lib/libdecnumber.a`，
默认（dpd）5 员；bid 组合自选。nm 真边（冻结于生成器）：decNumber 到 decContext；decimal32-dpd 到
decContext+decNumber+decimal64-dpd；decimal64-dpd 到 decContext+decNumber；decimal128-dpd 同 32；
bid 各件另到 bid2dpd+host-ieeeXX。DECNUMDIGITS 前置宏=头契约（≥34 全格式）；gstdint.h 经
rendered_headers also_as 渲染。

### libcody（✅ 已拆 8 原子，PROOF OK）
buffer / packet / fatal / resolver / client（协议）/ netclient（传输）/ server（协议）/ netserver（传输）。
与 cpp/cc1/fix 跨包边为零（mangled 名 oracle 实证）。nm 真边（冻结）：client 到 buffer+packet+server
（server=进程内 DirectProcess 真耦合）；resolver 到 server；server 到 buffer。
协议契约：EndLine() 空操作，帧终结 `\n` 由 PrepareToWrite() 落（Lex 断言缓冲收尾换行）；
HELLO 帧=`BeginLine;AppendWord("HELLO");AppendInteger(Version=1);AppendWord(agent,true,len);
AppendWord(ident,true,len);EndLine;PrepareToWrite`→DirectProcess。fatal.cc 的 SRCDIR
经 facts cspec defines 静态化（SRCDIR="libcody"）；Resolver 全虚无纯=可直构冒烟。

### libcc1（11 TU 到 7 原子）
- **libcc1-proto**（callbacks+marshall+connection+names+context 簇，G5 互调粘合）；
- **libcc1**（libcc1.cc 客户入口）/**libcp1**（libcp1.cc C++ 变体入口）；
- **libcc1plugin / libcp1plugin**（cc1/cp1 插件入口，ALTERNATIVES 之形）；
- **libcc1-findcomp**（findcomp.cc+compiler.cc 定位编译器件）。
nm 真边：connection 到 callbacks+marshall；libcc1/libcp1 到 callbacks+connection+marshall+names；
marshall 到 connection。

### fixincludes（7 TU 到 1 tool 原子）
fixincl 二进制为单功能点（头文件修复工具）；fixfixes/fixtests/fixlib/fixopts/procopen/server 为内部实现阶段
（G5 判据：无他人使用即粘合）。nm 真边（内部结构记录）：fixincl 到全六件；fixfixes/fixtests 到 fixlib；
fixlib 到 fixopts；server 到 procopen。

## 3. 工具型补遗
makeucnid/makeuname2c（libcpp 生成器）、gen*38（gcc 生成器已判工具）、fixincl（fixincludes）、
cxxtools（resolver/server 待判构建产物）——生成器/工具各自 kind，禁混入库。

## 4. 运行时库族损伤（tarball 实数，排除 testsuite）
libstdc++-v3（src 138+libsupc++ 64+config 49）、libgcc/soft-fp 134、libgfortran（generated 621+intrinsics 59+
runtime 21+io 17）、libquadmath（math 95+printf 16）、libgomp（config 60+运行时约 40）、libsanitizer
（sanitizer_common 85+tsan 43+asan 38+hwasan 23 等）、libgo（misc 49+go 45+runtime 35）、libatomic、libitm、
libvtv、libobjc、libssp、libdruntime/libphobos、libgrust 四件、libgcobol、libgm2 五件、libga68。
处置为逐 TU 原子化（nm oracle 边+装配件+直证），沿 gen_libiberty_split.py 范式分批推进。

## 5. 证据位与判据
nm oracle 实编位=/tmp/subpkgnm（易失，结论冻结本文）。真 TU/内含件判据：libdecnumber Makefile.in
`libdecnumber_a_OBJS` 对象表 + decDouble.c:145-146 `#include "decCommon.c"/"decBasic.c"` 内含拓扑。
C++ 包 nm 边须用 mangled 名解析（demangle 空格会碎符号列）并滤 vague-linkage（弱符号/多定名）。
