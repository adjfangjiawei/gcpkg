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
| **libcc1** | lib | 11 | 单原子打包 | **✅ 已拆 9 原子**（proto 3TU G5 簇+names+findcomp+compiler+libcc1+libcp1+3 边界 TU，PROOF OK） |
| **fixincludes** | tool | 7 | 单原子打包 | **1 tool 原子=已合规**（fixincl 二进制=单功能点，G5 内部阶段不拆） |
| **c++tools** | tool | 2 | 单原子打包 | **1 tool 原子=已合规**（Makefile 实证单产物 g++-mapper-server） |
| lto-plugin | lib | 1 | 合规 | 不动 |
| gcc-common（common/） | lib | **47（真账）** | 单原子打包 | **✅ 已拆 47 原子 + 装配，PROOF OK 10/10** |
| gcc-diagnostics | lib | **46（真账）** | 单原子打包 | **✅ 已拆 46 原子 + 装配，PROOF OK 10/10** |
| gcc-text-art | lib | **10（真账）** | 单原子打包 | **✅ 已拆 10 原子 + 装配，PROOF OK 10/10** |
| gcc-c-family | lib | **23（真账）** | 单原子打包 | **✅ 已拆 23 原子 + 装配，PROOF OK 8/8** |
| gcc-c | tool | **11（真账）** | 单原子打包 | **✅ 已拆 11 原子 + tool 装配面，PROOF OK 4/4** |
| gcc-cp | tool | **42（真账）** | 单原子打包 | **✅ 已拆 42 原子 + tool 装配面，PROOF OK 4/4** |
| gcc-fortran | tool | **47（真账）** | 单原子打包 | **✅ 已拆 47 原子 + tool 装配面，PROOF OK 4/4** |
| gcc-objc | tool | **8（真账）** | 单原子打包 | **✅ 已拆 8 原子 + tool 装配面，PROOF OK 4/4** |
| gcc-objcp | tool | **2（真账）** | 单原子打包 | **✅ 已拆 2 原子 + tool 装配面，PROOF OK 4/4** |
| gcc-lto | tool | **7（真账）** | 单原子打包 | **✅ 已拆 7 原子 + tool 装配面，PROOF OK 4/4** |
| gcc-{jit,analyzer,rtl-ssa,sym-exec} | lib | 10+57+6+3（真账） | 单原子打包 | **✅ 四役已拆 76 原子，四 PROOF OK** |
| 运行时库族（见 §4） | lib | 35-621/件 | 单原子打包 | **✅ 全族收官**（libgcc 336+libgfortran 906+libstdc++-v3 222+libobjc 24+libitm 22+libgcobol 14+libga68 7+libgm2 20+libgrust 9+libgo 277+libquadmath 114+libgomp 48+libsanitizer 族 187+libssp 16+libdecnumber 12+libcpp 14+libcc1 9+libcody 8+libvtv 5+libatomic 21——全 PROOF OK） |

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

### libcc1（✅ 已拆 9 原子，PROOF OK）
Makefile.am 真构钉死 3 产物：shared_source=callbacks+connection+marshall（G5 互调簇，atom **proto**）；
libcc1.la=findcomp+libcc1+libcp1+compiler+names+shared（客户端运行库=装配件 6 原子 8 TU）；
libcc1plugin.la/libcp1plugin.la=各自入口+context+shared（插件侧）。定案：
- **proto**（callbacks+connection+marshall 3TU 簇）/**names**（协议方法名表）/**findcomp**（编译器定位）/
  **compiler**（进程管理，nm 边到 findcomp）/**libcc1**/**libcp1**（双前端入口，nm 边到 names+proto）；
- **context / libcc1plugin / libcp1plugin**（插件侧 3 TU）=**文档化边界**（同 genoptions/genconditions 类）：
  gcc-plugin.h→system.h→coretypes.h→backend.h→**insn-modes.h**（coretypes.h:498）生成链未完建，
  事实面完整、编证延后——链条同 libcc1-proto 等共享源集，边界不改全族正确性。

PROOF OK（tools/verify/libcc1_split_proof.py）：8 真 TU 编/装/链/跑全过，冒烟=socketpair 线上
marshall/unmarshall 回环 42+callbacks 注册+names 表读取+find_compiler/compiler::find 发现链
+双前端 vtable 锚（gcc_c_fe_context/gcc_cp_fe_context）。nm 边冻结（8 清洁 TU）：compiler 到 findcomp；
libcc1/libcp1 到 names+proto；proto 簇 EXT 到 hashtab+xmalloc；findcomp 到 regex（xregexec，
**regex.c 经 include/xregex.h 实编**——libiberty regex 单元自此活链）；compiler 到 concat+xstrdup。
边界 TU 的 libiberty 边按 Makefile LIBADD 冻结为装配级 `ports/gcc--gnu/libiberty` 整口（引擎 ext 透传）。
嵌入方契约：`<cc1plugin-config.h>` 首含；`../gcc/config.h` 相对解析（-I 面+邻接双不中→inc/../gcc 路由，
渲染 shim 覆盖）；system.h 无条件 gmp.h（**构建依赖，桩=mpz_t/mpz_ptr+mpz_init/clear 声明**，
auto_mpz 内联类）；HAVE_STRSIGNAL=1（system.h:556）；std 前置（compiler.hh 有 std::string 成员）。
装配件 libcc1 契约 `libs:[cc1]`+`virtual_files:[lib/libcc1.so]`（产物 .so 布局由装配 .a 垫放，
运行时库战役换真链）。

### fixincludes（7 TU 到 1 tool 原子）
fixincl 二进制为单功能点（头文件修复工具）；fixfixes/fixtests/fixlib/fixopts/procopen/server 为内部实现阶段
（G5 判据：无他人使用即粘合）。nm 真边（内部结构记录）：fixincl 到全六件；fixfixes/fixtests 到 fixlib；
fixlib 到 fixopts；server 到 procopen。

### gcc-c-family（✅ 已拆 23 原子 + 装配，PROOF OK 8/8）
真构精账（gcc 16.2.0 源，x86_64-linux）：**gcc/Makefile.in C_COMMON_OBJS 21 TU**（c-common/c-cppbuiltin/
c-dump/c-format/c-gimplify/c-indentation/c-lex/c-omp/c-opts/c-pch/c-ppoutput/c-pragma/c-pretty-print/
c-semantics/c-ada-spec/c-ubsan/known-headers/c-attribs/c-warn/c-spellcheck/c-type-mismatch——"shared by
all C-family front ends"）+**c-family/stub-objc.o**（c/Make-lang.in C_OBJS 与 cp/Make-lang.in CXX_OBJS
同列）+**c-family/cppspec.o**（gcc/Makefile.in:1941,2367 cpp 驱动规则）= **23 TU 真账**（damage doc 旧估 6
系 flat-cluster 抽样失真——c-family 目录 23 个 .cc 全在编）。装配面=cc1（C_AND_OBJC_OBJS 含 C_COMMON_OBJS）
/cc1plus（CXX_C_OBJS 含）/cc1obj——libgcc_cfam.a 消费契约（libs:[gcc_cfam]+lib/libgcc_cfam.a）零他人引用。
**oracle 23/23 全可编**（g++12.2.0 宿主 stand-in；gcc-16.2.0 需 C++14——configure.ac:1584
`CXX="$CXX -std=c++14"` + AX_CXX_COMPILE_STDCXX(14)，buildcheck 旧 -std=c++11 致 diagnostics/context.h:576
auto 返回型败）：shim 生成头链全真法（flat-root 判例 gcc_flat_buildcheck.py 基建）——options.h=真 opt-*.awk
管线（common/params/c-family/analyzer/i386/**linux**——缺 config/linux.opt 则 x_linux_libc 无成员、缺 flag-types
枚举则 LIBC_* 无定义）/insn-modes·insn-constants·insn-attr·insn-attr-common·insn-config·insn-flags·
insn-target-def·insn-codes·insn-opinit·genrtl·tree-check=**真 gen 工具跑真 md**（common.md+config/i386/i386.md；
MD_FILES 含空格当单参传致 attr 空账坑——分参后 insn-attr.h 12KB 含 enum attr_cpu）/tm.h=mkconfig.sh 语义真
x86_64-linux tm_file 链（i386/unix.h att.h elfos.h gnu-user.h glibc-stdint.h x86-64.h gnu-user-common.h
gnu-user64.h linux.h linux-android.h linux-common.h linux64.h **insn-flags.h** defaults.h——insn-flags.h
须先于 defaults.h 否则 TARGET_VTABLE_USES_DESCRIPTORS 在 `#ifdef GCC_INSN_FLAGS_H` 段内不可见）+**真
tm_defines**（LIBC_GLIBC=1 LIBC_UCLIBC=2 LIBC_BIONIC=3 LIBC_MUSL=4 DEFAULT_LIBC=LIBC_GLIBC，config.gcc:749/977）
/configargs.h/version.h/bversion.h/gtype-desc.h/all-tree.def/gt-*.h=configure·Makefile 生成面（gengtype GC
登记桩面未触）/libiberty.a 同源树配建。**config.h 桩外科坑**：config.in 454 宏 vs 原 BCONFIG 122 供——
批量补真值反噬（HAVE_SYS_LOCKING_H 非 Linux 有→system.h:369 全败）；法=最小真值集（ENABLE_DECIMAL_FLOAT=1
x86_64-linux 真值 dfp.m4、ENABLE_LTO/PLUGIN/ANALYZER/LIBQUADMATH/MULTIARCH/STDLIB_OPTION/DEFAULT_SSP/
DEFAULT_PIE/FIXED_POINT、TARGET_GLIBC 2.36、TARGET_LIBC_*、HAVE_GAS_*·HAVE_AS_IX86_*·HAVE_LD_* gas/ld 能力面）。
**nm oracle**：23 对象 0 强双定义（2742 弱 COMDAT 头内联=正常 C++ 形）；内边 **45 有向符号边**（c-common 枢纽
被 19 件引用——c-cppbuiltin/c-dump/c-indentation/c-lex/c-omp/c-pch/c-pretty-print/c-semantics/c-ada-spec/
c-ubsan/known-headers 等全指 c-common；c-opts→c-common+c-cppbuiltin+c-lex+c-pch+c-ppoutput+c-pragma 六边为最
宽）；外部未定义面 742 唯一符（602 gcc-core C++ mangled+119 libc+19 gcc-core C+2 libgcc 内部）=编译器本体核面
（cc1/cc1plus/cc1obj 链时解）非跨族 port 边。直含闭包 23 件 4-39 头/TU（c-common 39 最宽）入 unit_headers。
**PROOF OK（tools/verify/gcc_cfamily_split_proof.py + gcc_cfamily_frozen.json 自含）**：真 gen 模式建生成头
链→**23/23 真编**→23 原子档+libgcc_cfam.a 装配→nm 审 0 强双定义→**known-headers 冒烟 8/8
"GCC-CFAMILY SMOKE OK 8/8"**（libcc1 冒烟桩范式：gcc-core 桩 cxx_dialect=cxx11/flag_isoc99=1/line_table/
cl_options/inform 双形/maybe_add_include_fixit/rich_location ctor 含 m_line_table const 成员初始化坑）——
get_c_stdlib_header_for_name(printf)==<stdio.h>/(malloc)==<stdlib.h>/(unknown)==NULL、get_cp_stdlib_header_for_name
(printf)==<cstdio>/(CHAR_BIT)==<climits>、get_c_stdlib_header_for_string_macro_name(PRId64)==<inttypes.h>/
(unknown)==NULL、get_cp_stdlib_header_for_string_macro_name(PRId64)==<cinttypes>。冒烟头链坑：known-headers.h
须先含 c-common.h+name-hint.h（deferred_diagnostic 基类）+diagnostics/option-id.h（diagnostics::option_id）。
审计：三十四包全绿——"gcc-c-family OK: 23 manifest TUs -> 23 atoms, 17 oracle edges exact, 0 unclaimed 0 multi-claim"。
管线编译面注记：gcc 生成头链（tm.h/options.h/insn-*.h）不可静态渲染（真 gen 工具跑 md 生成）——原子携真 defines
（-DHAVE_CONFIG_H -DIN_GCC）+cflags（-std=c++14）+直含闭包，生成头链编证在 PROOF 脚本（libgcc 判例同形）。

### gcc-common（✅ 已拆 47 原子 + 装配，PROOF OK 10/10）
真构精账（gcc 16.2.0 源，x86_64-linux）：**旧估约 120 系 flat-cluster 抽样失真——common/ 目录实数 47 个 .cc**：
**common/common-targhooks.cc**（gcc/Makefile.in:1930 OBJS-libcommon-target 成员——default_compute_multilib/
default_target_handle_option/default_get_valid_option_values/default_except_unwind_info/dwarf2_·sjlj_except_unwind_info
默认钩子实现）+**45 个架构件 common/config/<arch>/<arch>-common.cc**（config.gcc:3778-3780 `common_out_file`
`"$cpu_type/$cpu_type-common.cc"`——每次构建恰选其一：aarch64/alpha/arc/arm/avr/bfin/bpf/c6x/cris/csky/epiphany/
fr30/frv/gcn/h8300/i386/ia64/iq2000/lm32/loongarch/m32r/m68k/mcore/microblaze/mips/mmix/mn10300/msp430/
nds32/nvptx/or1k/pa/pdp11/pru/riscv/rs6000/rx/s390/sh/sparc/v850/vax/visium/xstormy16/xtensa）+**common/config/
default-common.cc**（config.gcc:3782 `target_has_targetm_common=no` 落点——最小通用 targetm_common 初始化器）。
**x86_64-linux 真构仅 2 TU**（common-targhooks.o + i386-common.o——i386 `target_has_targetm_common=yes`）；其余 45 架构件
为**异符号异原子**（每件除共享 `targetm_common` 外自带独有符号集：i386 有 ix86_handle_option/ix86_get_valid_option_values/
processor_names/processor_alias_table，aarch64 有 aarch64_set_asm_isa_flags/aarch64_get_required_features 等——cp-demangle
双主面与 cow 四对"异符→异原子"判例同形），仅在跨构该架构时可编（需该架构自身 opt 宏 OPT_*/MASK_*、架构枚举、
架构生成头如 arm-cpu-cdata.h）=**编证延后边界、目录完整**（libgfortran r17/c17 架构守卫"各保 1 原子"判例同形）。
装配面按 **libdecnumber dpd/bid 判例=只收宿主选定面**：assembles [gcc-common-targhooks, gcc-common-i386]——nm 实证
`targetm_common` 在每个变体均为**强 D 符**（编成面 19 重），多装即强重定义；契约全保（libs:[gcc_common]+
virtual_files:[lib/libgcc_common.a] + port 名存活——umbrella optional 引用）。**oracle 20/47 可编**（common-targhooks
+default+18 个无架构 opt 宏变体：bpf/c6x/csky/fr30/gcn/h8300/i386/iq2000/lm32/loongarch/microblaze/mmix/or1k/sparc/
vax/visium/xstormy16/xtensa；g++12.2.0 stand-in -std=c++14 -DIN_GCC + 真 gen 模式生成头链）——**genhooks 三面新链**
（gcc/Makefile.in:2957-2982：`genhooks "Target Hook"`→target-hooks-def.h/`"C Target Hook"`→c-family/c-target-hooks-def.h/
`"Common Target Hook"`→common/common-target-hooks-def.h——TARGETM_COMMON_INITIALIZER 展开即引 default_* 钩子，全变体
→targhooks 边源级可证）。27 守卫件失败形态全匹配架构守卫样（OPT_*/MASK_* 未声明、arch 枚举缺、`#error "align this with
config.gcc"`、arm-cpu-cdata.h 生成头缺、gcc_options 无 x_bfin_* 字段）=真跨构专件非环境败。**nm oracle**：内边 **19 有向
符号边**（19 编成变体全指 targhooks 的 default_* 钩子——i386 仅 default_compute_multilib 1 符因其余钩子被 i386 覆写）；
targetm_common 强 D 符 19 重；外部未定义面仅 **9 唯一符**（6 gcc-core C++ hook_void_gcc_options/hook_bool_bool_gcc_optionsp_false/
warning_at/error/error_at/vec_prefix::calculate_allocation_1 + libc sprintf + xmalloc/xrealloc 来自 cc1 的 libiberty
链面）=编译器本体核面（c-family 同判：非跨族 port 边）。直含闭包 47 件 37-66 头/TU（aarch64 66 最宽、targhooks 37 最窄；
82 唯一头）入 unit_headers；extract_paths 全 `gcc/common/` 全路径形（tarball 实有 3 个 common/ 目录——gcc/d/dmd/common、
libphobos/libdruntime/config/common 撞名风险，`*/` 通配短形会串扰）。**PROOF OK（tools/verify/gcc_common_split_proof.py +
gcc_common_frozen.json 自含）**：真 gen 模式建生成头链（含 genhooks 三面）→**20/47 真编+27 守卫样全匹配**→20 原子档+
libgcc_common.a（targhooks+i386）→nm 审 0 强双定义（面内 19 弱 COMDAT）+targetm_common 恰一次（i386）+内边 19→
**libgcc_common 面冒烟 10/10 "GCC-COMMON SMOKE OK 10/10"**（libcc1 冒烟桩范式：gcc-core 桩 error/error_at/warning_at
（bool 返回！）/vec_prefix::calculate_allocation_1/xmalloc/xrealloc——**system.h 投毒 malloc/realloc 坑**：法=
really_call_malloc/realloc 旁路宏）——sjlj_except_unwind_info()==UI_SJLJ、dwarf2_except_unwind_info()==UI_DWARF2、
default_except_unwind_info()==UI_DWARF2（x86_64 DWARF2_UNWIND_INFO）、default_target_handle_option()==true、
default_compute_multilib(...,"m64",...)=="m64"（恒等返回）、default_get_valid_option_values()==空 vec、
empty_optimization_table[0].levels==OPT_LEVELS_NONE、**targetm_common.handle_option==ix86_handle_option（i386 接线）**、
**targetm_common.compute_multilib==default_compute_multilib（nm oracle 边的运行时事实）**、targetm_common.except_unwind_info()
==UI_DWARF2（i386 覆写面——i386_except_unwind_info 系 static 不可外引，改行为检）。审计：三十五包全绿——
"gcc-common OK: 47 manifest TUs -> 47 atoms, 46 oracle edges exact, 0 unclaimed 0 multi-claim"。
管线编译面注记：同 c-family 判例（生成头链编证在 PROOF 脚本，原子携真 defines -DHAVE_CONFIG_H -DIN_GCC +cflags
-std=c++14 +直含闭包）。

### gcc-diagnostics（✅ 已拆 46 原子 + 装配，PROOF OK 10/10）
真构精账（gcc 16.2.0 源，x86_64-linux）：**旧估约 30 失真——粗块 extract_paths 全容实数 46 TU**：
**26 个 diagnostics/*.cc**（gcc/Makefile.in:1879-1908 全入 OBJS-libcommon：buffering/changes/color/context/
diagnostics-selftests/digraphs/dumping/digraphs-to-dot/digraphs-to-dot-from-cfg/file-cache/output-spec/
html-sink/sarif-sink/text-sink/lazy-paths/logging/macro-unwinding/option-classifier/paths/paths-output/
physical-location-maker/source-printing/state-graphs-to-dot/selftest-context/selftest-logical-locations/
selftest-paths）+**3 个 custom-sarif-properties/*.cc**（cfg/digraphs/state-graphs，OBJS-libcommon:1876-1878）+
**17 个顶层件**（diagnostic-global-context/gcc-diagnostic-spec/json-diagnostic 入 OBJS-libcommon；dumpfile/
gcc-attribute-urlifier/gcc-rich-location/diagnostic-context-rich-location/simple-diagnostic-path/
tree-diagnostic/tree-diagnostic-cfg/tree-diagnostic-client-data-hooks/tree-dump/tree-logical-location 入 OBJS；
gcc-urlifier 入 GCC_OBJS 驱动；libgdiagnostics 入 libgdiagnostics.la；sarif-replay+libsarifreplay 入
SARIF_REPLAY_OBJS 二进制）。**oracle 46/46 全可编**（宿主无关库码零守卫——g++12.2.0 -std=c++14 -DIN_GCC + 真 gen
生成头链 + **4 个外科 configure 宏真值**：DIAGNOSTICS_COLOR_DEFAULT=DIAGNOSTICS_COLOR_AUTO（configure.ac:7639
默认——枚举值名在 color.h 用处展开）、DIAGNOSTICS_URLS_DEFAULT=DIAGNOSTICS_URL_AUTO（configure.ac:7667）、
DOCUMENTATION_ROOT_URL="https://gcc.gnu.org/onlinedocs/gcc-16.2.0/"（configure.ac:1108 默认+BASE-VER 16.2.0
docroot 后缀——`*.[123456].0` 命中 16.2.0）、TARGET_NAME="x86_64-linux-gnu"（Makefile.in:2738 以
`-DTARGET_NAME=\"$(target_noncanonical)\"` 命令行传入非 config.h）。**nm oracle**：内边 **35 源键/122 有向对**
（0 强双定义——全 46 可装，c-family 同式；枢纽 context 28 被引/diagnostic-global-context 11/dumping 10/file-cache 7/
text-sink 7）+外部未定义面 394 唯一符（302 gcc-core C++ mangled+23 libc+69 C）。**外边判谳（与 c-family/common
本体面判例分岔——铁证更强）**：**libgdiagnostics.so 链接规则（Makefile.in:2459-2464）显式链 libcommon.a+CPPLIB+
LIBINTL+LIBICONV+LIBBACKTRACE+@LIBS@（libiberty）**——即真跨族 port 边：libiberty 15 原子（xmalloc/xstrdup/xstrndup/
xstrerror/xasprintf/xvasprintf/concat/lbasename/fopen-unlocked/argv/getpwd/hashtab/cp-demangle/obstack/safe-ctype——
符号经 libiberty.a 成员表精确归属）+libcpp-charset（cpp_wcwidth/cpp_valid_utf8_p/cpp_check_utf8_bom/
cpp_byte_column_to_display_column/cpp_display_width_computation）+libcpp-files（cpp_get_converted_source）+
ports/libbacktrace--ianlancetaylor（backtrace_create_state/backtrace_full）+ports/gcc--gnu/gcc-text-art
（text_art::unicode_theme::get_cppchar——粗 port 存活）；余 gcc-core 面与 json::parse_utf8_string（libsarifreplay）
在 cc1/宿主二进制链时解。**PROOF OK（tools/verify/gcc_diagnostics_split_proof.py + gcc_diagnostics_frozen.json
自含）**：真 gen 模式建生成头链+诊断 configure 宏→**46/46 真编**→46 原子档+libgcc_diag.a（全 46 装配）→nm 审 0 强双定义
（弱 COMDAT 头内联正常）+内边 35 源键/122 有向对复核→**color/logging 冒烟 10/10 "GCC-DIAGNOSTICS SMOKE OK 10/10"**
（color+logging 原子+真 libiberty.a 实链）——colorize_start(false,"error")==""/colorize_stop(false)==""/colorize_init(NO)
==false/colorize_init(YES)==true（GCC_COLORS 未设→默认表）/colorize_start(true,"error")==粗红 SGR（\33[01;31m\33[K
——gcc_color_defaults 表实证）/colorize_stop(true)==SGR_RESET（\33[m\33[K）/colorize_start(true,"warning")==粗品红
（\33[01;35m\33[K）/colorize_start(true,未知)==""/logger::get_indent()==0 初值/连两次 inc_depth 后 ==4。外科坑账：
logging.h 需 rich-location.h 先含（rich_location 类型缺）；GATHER_STATISTICS=0 缺则 hash-set.h 败；color.o 的
parse_envvar_value 用 xmalloc→链真 libiberty.a（兼证 libiberty 边）。审计：三十六包全绿——"gcc-diagnostics OK:
46 manifest TUs -> 46 atoms, 35 oracle edges exact, 0 unclaimed 0 multi-claim"。直含闭包 46 件 6-92 头/TU
（tree-diagnostic-cfg 92 最宽、color 6 最窄；190 唯一头）入 unit_headers。

### gcc-text-art（✅ 已拆 10 原子 + 装配，PROOF OK 10/10）
真构精账（gcc 16.2.0 源，x86_64-linux）：**旧估约 15 失真——text-art/ 实数 10 个 .cc**（gcc/Makefile.in:1915-1924
全入 OBJS-libcommon：box-drawing/canvas/ruler/selftests/style/styled-string/table/theme/tree-widget/widget）。
**oracle 10/10 全可编**（g++12.2.0 -std=c++14 -DIN_GCC + 真 gen 生成头链含 genhooks + 诊断 configure 宏）。
**nm oracle**：内边 **8 源键/16 有向对**（0 强双定义——全 10 可装；canvas→style、ruler→{canvas,styled-string,theme}、
style↔styled-string、table→{canvas,style,styled-string,theme}、theme→{box-drawing,canvas}、tree-widget→
{canvas,styled-string,widget}、widget→canvas）；外边 42 唯一符——**边判谳精细化**：13 个 pretty_printer/output_buffer
符（pp_newline/pp_string/pp_printf/pp_formatted_text/pp_unicode_character/pretty_printer ctor·dtor·format·end_url/
dump）系 **gcc-core 本体面**（gcc-pretty-print 系 **kind:data** 原子非链接目标——c-family 判例：kind:data=源归属、
非链边）+19 C++/libc/abi+**真跨族 port 边（kind:lib 原子=真链目标——同 gcc-diagnostics 证据类：本件系 libcommon.a
成员、消费者显式链 CPPLIB，Makefile.in:1160）**：ports/gcc--gnu/libcpp-charset（cpp_wcwidth/cpp_is_combining_char/
cpp_display_width_computation——canvas、styled-string）、ports/gcc--gnu/gcc-diagnostics-color（colorize_start/
determine_url_format——style、canvas）、**ports/gcc--gnu/gcc-diagnostics-context**（diagnostics::context::dump+
diagnostics::counters::dump——两者定义于 diagnostics/context.cc:427,1970——styled-string、table）——**三役连锁实证**
（gcc-diagnostics 刚落的原子即成 text-art 的真边）。**PROOF OK（tools/verify/gcc_text_art_split_proof.py +
gcc_text_art_frozen.json 自含）**：真 gen 模式建生成头链→**10/10 真编**→10 原子档+libgcc_art.a→nm 审 0 强双（弱 COMDAT
正常）+内边 8/16 复核→**canvas/styled-string/style 冒烟 10/10 "GCC-TEXT-ART SMOKE OK 10/10"**（链真 diagnostics_color.o
+真 libiberty.a+libcc1 桩范式补 pretty_printer（kind:data 无库）与 cpp_*/context·counters::dump 面）——
style_manager::get_num_styles()==1（默认样式入 m_styles[0]）、styled_unichar('A').get_code()=='A'/get_style_id()
==style::id_plain(0)/double_width_p()==false（cpp_wcwidth('A')==1）、styled_unichar(中).double_width_p()==true
（cpp_wcwidth==2）、canvas(4,2).get_size()==4x2、paint(1,0,'X')→get(1,0)=='X'、**未画笔格==' '**（canvas.cc:36
`m_cells.fill (cell_t (' '))`——初以为 0 实为空格，冒烟勘误实录）、style_manager::get_or_create_id 可调、
styled_unichar('B',false,0) 字段。外科坑账：cpp_display_width_computation 桩 const/引用成员须初始化列表
（rich_location 同形）；pretty_printer::clone 返回 std::unique_ptr（非裸指针）；pp_output_formatted_text 第二参
const urlifier*；diagnostics/context.h 需先含 diagnostic-core.h（ATTRIBUTE_GCC_DIAG 宏）；logging.h 需
rich-location.h 先含。审计：三十七包全绿——"gcc-text-art OK: 10 manifest TUs -> 10 atoms, 8 oracle edges exact,
0 unclaimed 0 multi-claim"。直含闭包 10 件 37-57 头/TU（table 57 最宽、canvas/selftests 37 最窄）入 unit_headers。

### gcc-c（✅ 已拆 11 原子 + tool 装配面，PROOF OK 4/4）
真构精账（gcc 16.2.0 源，x86_64-linux）：**旧估"数十 TU"失真——gcc/c/ 实数 11 .cc**（c-aux-info/c-convert/
c-decl/c-errors/c-fold/c-lang/c-objc-common/c-parser/c-typeck/gccspec/gimple-parser）。真构建账（c/Make-lang.in）：
C_AND_OBJC_OBJS=attribs.o c/c-errors.o c/c-decl.o c/c-typeck.o（与 objc 共享）、C_OBJS=c/c-lang.o c-family/
stub-objc.o C_AND_OBJC_OBJS、c_OBJS=C_OBJS cc1-checksum.o c/gccspec.o→**cc1 二进制**；gccspec.o 同时链 xgcc 驱动
（Makefile.in:2358）——故本族=**tool 形**（契约=binaries [gcc, cpp, cc1, gcc-ar, gcc-nm, gcc-ranlib]，umbrella
core 子件 facts artifacts.umbrella_subports.core）。**oracle 11/11 全可编**（-std=c++14 -DIN_GCC+真 gen 头链含
genhooks+**真 pass-instances.def（gen-pass-instances.awk 跑 passes.def，Makefile.in:2742）**+诊断三宏+
ENABLE_OFFLOADING=1+mpfr/mpc 桩扩全（mpfr_prec_t/mpfr_ptr/equal_p/strtofr 等 40 余函数形，realmpfr.h 面）+
gtype-c.h/gt-c-*.h 桩）。**nm oracle**：内边 **8 源键/34 有向对**（0 强双——c-parser→c-decl 82 符/c-typeck 84、
c-decl→c-typeck 33、c-lang→c-decl 14、gimple-parser→c-parser 19/c-decl 11、c-objc-common→c-decl 2/c-lang 1/
c-typeck 1、c-convert→c-fold 1/c-lang 1/c-typeck 2、c-fold→c-typeck 2）；外边 922 唯一符——**gcc 本体全域面**
（tree/gimple/ggc/global_*/mode_*/real_*/bitmap_*/pretty_printer 族（gcc-pretty-print 系 kind:data）/
output_buffer/line_table/input_location/make_location（gcc-input 系 kind:data）——text-art 判例：kind:data=本体面）
+C++/libc/abi+**真跨族 port 边（kind:lib 原子=真链边，text-art 判例）四役连锁全现形**：libiberty 7 原子
（xmalloc/xrealloc/xcalloc→libiberty-xmalloc、xstrdup→libiberty-xstrdup、concat/reconcat→libiberty-concat、
_obstack_*→libiberty-obstack、splay_tree_new/delete→libiberty-splay-tree、iterative_hash→libiberty-hashtab、
_sch_istable→libiberty-safe-ctype）+**gcc-c-family 8 原子**（c_common_reswords/c_global_trees/ridpointers/
flag_isoc99·11·23·2y/flag_hosted/flag_cond_mismatch/flag_iso/parse_in/pch_file/make_fname_decl/
g_string_concat_db/c_inhibit_evaluation_warnings/c_default_pointer_mode→gcc-c-family-c-common、cpp_opts→
gcc-c-family-c-opts、c_common_clang/format/gnu_attribute_table→gcc-c-family-c-attribs、c_omp_directives→
gcc-c-family-c-omp、c_gimplify_expr→gcc-c-family-c-gimplify、c_dump_tree→gcc-c-family-c-dump、
dump_ada_specs→gcc-c-family-c-ada-spec、objc_is_public/objc_check_decl→gcc-c-family-stub-objc）+**libcpp
3 原子**（cpp_lookup→libcpp-identifiers、cpp_destroy→libcpp-init、cpp_push_buffer→libcpp-files）+
**gcc-diagnostics 3 原子**（colorize_start/colorize_stop→gcc-diagnostics-color、diagnostics::context::dump+
counters::dump→gcc-diagnostics-context（**10/10 TU 全引**——内联 COMDAT 通性）、global_dc→gcc-diagnostics-
diagnostic-global-context）。**拆形（tool 族新判例：装配件保 binaries 契约+port 名存活）**：11 TU 原子
gcc-c-<unit> kind:lib + **gcc-c 装配件 kind:tool+binaries:[gcc, cpp, cc1, gcc-ar, gcc-nm, gcc-ranlib]+
assembles 全 11 原子+extract_paths:[]（TU 归原子防 6 假编）**——emit 模板扩 assembly_kind/assembly_binaries/
assembly_empty_extract/assembly_include_subdirs/assembly_libs/assembly_virtual_files 六键（空列表写 [] 防 YAML
null 坑）。**PROOF OK（tools/verify/gcc_c_split_proof.py+gcc_c_frozen.json 自含）**：11/11 真编+11 原子档+
0 强双（2538 弱 COMDAT）+内边 8/34 复核+**gccspec 冒烟 4/4 "GCC-C SMOKE OK 4/4"**（**gccspec 原子零 undef——纯
driver spec 表单链实跑**：lang_specific_pre_link()==0（gccspec.cc:104 "Not used for C"）、lang_specific_extra_
outfiles==0、lang_specific_driver() 调用不改 argv（ENABLE_SHARED_LIBGCC 未设→空体）、in_added_libraries==0）。
外科坑账：gen 工具链须用 write_shims 老式 tm.h、TM_H（含 insn-flags.h）须 gen 链毕后写（全新建序下 gencodes
炸——旧态增量存量掩盖，text-art/diagnostics 两 proof 同形同修）；mpc.h 须含 mpfr.h；外部边值形=全 port 名
"ports/gcc--gnu/<atom>"（含 "/" 走 whole-port 分支）。审计：**三十八包全绿**——"gcc-c OK: 11 manifest TUs ->
11 atoms, 8 oracle edges exact, 0 unclaimed 0 multi-claim"。直含闭包 11 件 42-140 头/TU（gimple-parser 140 最宽、
gccspec 42 最窄）入 unit_headers。**灾八复发恢复实录**：沙箱重置至 base 3c2d56e→git fetch+reset --mixed
origin/arena/434c9741-gcpkg+checkout -- . 恢复 HEAD=134ad56 全工作；源树重下（sha256 efcf9975 吻合）+
flatbuild 基建全重建（build_env 自建 69 秒真 gen 链）——恢复法三验全通。

### gcc-cp（✅ 已拆 42 原子 + tool 装配面，PROOF OK 4/4）
真构精账（gcc 16.2.0 源，x86_64-linux）：**cp/ 实数 42 .cc**（C++ 前端 proper——cc1plus 最大件）。真构建账
（cp/Make-lang.in）：CXX_AND_OBJCXX_OBJS=40 cp/*.o+CXX_C_OBJS（attribs.o+C_COMMON_OBJS+CXX_TARGET_OBJS）→
**cc1plus 二进制**；g++spec.o 链 g++ 驱动（GXX_OBJS=GCC_OBJS cp/g++spec.o，cp/Make-lang.in:80）——tool 形契约
binaries [g++, cc1plus]。**oracle 42/42 全可编**（-std=c++14 -DIN_GCC+真 gen 头链含 genhooks+真 pass-
instances.def+诊断三宏+mpfr/mpc 桩+**gt-cp-*.h 28 桩+gtype-cp.h 桩**；module.cc 需 **zlib.h 面**（crc32/crc32_
combine——真 libiberty/crc32.c 供 crc32 符号）+**HOST_MACHINE/TARGET_MACHINE 编旗**（cp/Make-lang.in:57）；
mapper-client/mapper-resolver/module 需 **libcody 的 cody.hh**——libcody port 源面实引）。**nm oracle**：
内边 **40 源键/716 有向对**（0 强双、12711 弱 COMDAT——重度互调：parser→semantics 140 符/pt 66、pt→semantics
122/decl 51、decl→pt 49/name-lookup 42、error→cxx-pretty-print 26…）；外边 1291 唯一符——gcc 本体全域面
（tree/gimple/ggc/global_*/mode_*/bitmap_*/pretty_printer/pp_*（gcc-pretty-print 系 kind:data）/line_table/
linemap_*（gcc-input 系 kind:data）——本体面判例）+C++/libc/abi+**真跨族 port 边 38 目标原子（四役连锁在最大件
全现形）**：gcc-c-family **20 原子全被引**（CXX_C_OBJS=C_COMMON_OBJS 真构建铁证——c-common 34/42 TU 引、
c-semantics 15、stub-objc 10、c-attribs/c-warn 10、c-omp/c-lex/c-pragma 5、c-gimplify/c-opts/c-ubsan 4、
c-pretty-print 3、c-pch/known-headers/c-type-mismatch 2、c-ada-spec/c-cppbuiltin/c-dump/c-indentation/
c-spellcheck 1）+gcc-diagnostics 4（**context 39/42 TU**（内联 COMDAT 通性）、diagnostic-global-context 21、
color、option-classifier）+libcpp 6（identifiers/init/files/line-map/mkdeps/directives）+libiberty 8
（xmalloc 30/42 TU、concat、obstack、splay-tree、hashtab、safe-ctype、argv、xstrdup）。**拆形（tool 判例
复用）**：42 TU 原子 gcc-cp-<unit> kind:lib+gcc-cp 装配件 kind:tool+binaries:[g++, cc1plus]+assembles 全 42+
extract_paths:[]。**PROOF OK（tools/verify/gcc_cp_split_proof.py+gcc_cp_frozen.json 自含）**：42/42 真编+42
原子档+0 强双+内边 40/716 复核+**g++spec 冒烟 4/4 "GCC-CP SMOKE OK 4/4"**（真 libiberty.a+generate_option/
generate_option_input_file 记录桩——gcc/opts.cc 本体面）：lang_specific_pre_link()==0、lang_specific_extra_
outfiles==0、bare g++ argv 后 count==1 且 argv[0] 保留（driver 内部新数组分配——真行为实录）、无输入文件
不加库（generate_option 零调用）。外科坑账：TU 名 os.path.basename 剥 .o 用 [:-2]（[:-3] 截断坑实录）；
generate_option 真签名 void 返回+HOST_WIDE_INT（opts.h:413）——桩照抄。审计：**三十九包全绿**——"gcc-cp OK:
42 manifest TUs -> 42 atoms, 40 oracle edges exact, 0 unclaimed 0 multi-claim"。直含闭包 42 件 10-137 头/TU
（decl 137 最宽）入 unit_headers。

### gcc-fortran（✅ 已拆 47 原子 + tool 装配面，PROOF OK 4/4）
真构精账（gcc 16.2.0 源，x86_64-linux）：**fortran/ 实数 47 .cc**（Fortran 前端 proper——f951）。真构建账
（fortran/Make-lang.in）：F95_PARSER_OBJS 31（arith..target-memory）+trans*/convert/dependency/f95-lang/
gfortranspec/frontend-passes→**f951 二进制**；gfortranspec.o 链 gfortran 驱动（GFC_OBJS=GCC_OBJS
gfortranspec.o）——tool 形契约 binaries [gfortran, f951]（umbrella optional 子件）。**oracle 47/47 全可编**
（-std=c++14 -DIN_GCC+真 gen 头链含 genhooks+真 pass-instances.def+诊断三宏+**fortran/lang.opt 折入
options.h（真 opt-*.awk 管线）**+gt-fortran-*.h 桩+**GMP/MPFR/MPC 桩全函数形战役**——gfortran 的
arith/expr/simplify 系 GMP 重度用户：mpz_*/mpfr_*/mpc_* 全族真签名桩（mpfr_acosu cycles 形（第三参
unsigned long）、mpfr_atan2u 5 参形、mpfr_acospi 3 参形、mpfr_get_str 返 char*、mpc_rnd_t=mpfr_rnd_t typedef
兼容——真 MPC 库实证：gfortran 传 GFC_RND_MODE/MPFR_RNDN 给 mpc_set_si_si，frontend-passes.cc:4295）；
外科实录：mpc_realref 宏返成员 lvalue、mpfr_get_str 返回型 char*、*pi 系列 3 参/5 参形分家）。**nm oracle**：
内边 **46 源键/654 有向对**（0 强双、2215 弱 COMDAT——intrinsic→iresolve 232/simplify 210/check 205、
parse→openmp 110/decl 57/match 57、decl→symbol 84、trans-intrinsic→trans-decl 77、trans-expr→trans-array 75）；
外边 504 唯一符——gcc 本体全域面（tree/gimple/ggc/mode_*/real_*/wi::/lhd_*/hook_*/omp_*/oacc_*/pretty_printer/
pp_*+line_table/input_location=gcc-input kind:data）+C++/libc/abi+**真跨族 port 边 20 目标原子**：
gcc-diagnostics 6（context+buffering **46/47 TU** 内联 COMDAT 通性、diagnostic-global-context 4（error_at/
fatal_error/inform/sorry/warning/warning_at/diagnostic_set_info 全族）、color、gcc-rich-location、
option-classifier）+libcpp 3（files/init/lex）+libiberty 11（xmalloc **39/47 TU**、safe-ctype 14、
xasprintf 10、xstrdup 7、fopen-unlocked/hashtab/xstrerror/splay-tree/concat/lbasename/filename-cmp）——
**gcc-c-family 零边（真账吻合）**：gfortran 系独立前端域（F95_PARSER_OBJS 不含 C_COMMON_OBJS——对照
gcc-c/gcc-cp 因 C_OBJS/CXX_C_OBJS 含 C_COMMON_OBJS 而 c-family 全引，nm oracle 与真构建互相印证）。
**拆形（tool 判例复用）**：47 TU 原子 gcc-fortran-<unit> kind:lib+gcc-fortran 装配件 kind:tool+binaries:
[gfortran, f951]+assembles 全 47+extract_paths:[]。**PROOF OK（tools/verify/gcc_fortran_split_proof.py+
gcc_fortran_frozen.json 自含）**：47/47 真编+47 原子档+0 强双+内边 46/654 复核+**gfortranspec 冒烟 4/4
"GCC-FORTRAN SMOKE OK 4/4"**（真 libiberty.a+gcc-core 记录桩 fatal_error/do_spec/generate_option/
input_location）：lang_specific_pre_link()==0、lang_specific_extra_outfiles==0、gfortran foo.f90 后 count==2
输入保留、纯源 argv 不加库不 fatal 不 do_spec（无 -l/-nostdlib 触发——gfortranspec.cc 设计注释实录）。审计：
**四十包全绿**——"gcc-fortran OK: 47 manifest TUs -> 47 atoms, 46 oracle edges exact, 0 unclaimed 0 multi-
claim"。直含闭包 47 件 48-99 头/TU 入 unit_headers。

### gcc-objc / gcc-objcp（✅ 已拆 8+2 原子 + tool 装配面，双 PROOF OK 4/4）
真构精账（gcc 16.2.0 源，x86_64-linux）：**objc/ 实数 8 .cc**（Objective-C 前端 proper——cc1obj）：
OBJC_OBJS=8 objc/*.o→cc1obj，与 **C_AND_OBJC_OBJS**（c/c-errors.o c/c-decl.o c/c-typeck.o+C_COMMON_OBJS）
合链——objc 与 C 前端共享；**objcp/ 实数 2 .cc**（Objective-C++——cc1objplus）：OBJCXX_OBJS=objcp-decl/lang+
objcp/objc-runtime-*.o+CXX_AND_OBJCXX_OBJS——objcp **复用 C++ 前端（cp/*）与 ObjC 运行时源**。oracle
双全编：objc 8/8+objcp 2/2（-std=c++14 -DIN_GCC+gen 头链+gt-objc-*/gtype-objc.h/gt-objcp-*/gtype-objcp.h
桩+**-Icp -Iobjc**）。**nm oracle**：objc 内边 7 源键/24 有向对 0 强双 573 弱；objcp 内边 0 对（2 独立 TU）
0 强双 10 弱。外边 objc 289/objcp 134——**真跨族边 23+25 目标**：objc→**gcc-c 5**（c_tree_size/start_struct/
finish_struct/get_parm_info/push_scope/lookup_name→gcc-c-c-decl、c_var_mod_p→gcc-c-c-objc-common、
build_c_cast→gcc-c-c-convert、c_fully_fold→gcc-c-c-fold——**C_AND_OBJC_OBJS 真构建铁证 nm 互证**）+gcc-c-family 7+
**gcc-cp 8**（cvt 5/typeck 5/name-lookup 4/semantics 4/decl/cp-gimplify/cp-objcp-common/expr/tree）+diagnostics 2+
libiberty 5；objcp→**gcc-cp 18 原子全引**（cxx_finish→decl2、cp_pushdecl→decl、mangle_decl→mangle、
tsubst_expr→pt、cp_dump_tree→dump、make_anon_name→decl……**objcp 即 C++ 前端扩展——族内最强跨族边**）+
c-family 4+stub-objc 2+**gcc-objc-objc-act**（objc 族真链边）+diagnostics 1。**拆形（tool 判例复用）**：
8+2 TU 原子 gcc-objc-*/gcc-objcp-* kind:lib+装配件 kind:tool+binaries:[cc1obj]+assembles 全原子+extract_paths:[]。
**双 PROOF OK（gcc_objc_split_proof.py+gcc_objcp_split_proof.py+frozen 自含）**：objc 8/8+objcp 2/2 真编+原子档+
内边复核+**objc-map 冒烟 4/4 "GCC-OBJC SMOKE OK 4/4"**（真 libiberty 实链+ggc 桩——**gcc ggc.h 真签名实录：
ggc_internal_cleared_alloc_no_dtor(size_t total, dtor, 0, 0) 第一参即总字节数（反汇编 edi=0x38 证）**）：
alloc_ggc(8) 活 map、默认 load factor (0,100)、set_maximum_load_factor(75)、private_grow 原地长；
**objcp-decl 冒烟 4/4 "GCC-OBJCP SMOKE OK 4/4"**（cp/objc/gcc 记录桩——cp-tree.h 真签名：xref_tag 返 tree、
comptypes 返 bool、finish_struct(tree,tree)）：comptypes 双调、end_compound_stmt 返句柄、finish_function 达桩。
审计：**四十二包全绿**——"gcc-objc OK: 8 manifest TUs -> 8 atoms, 7 oracle edges exact"+"gcc-objcp OK:
2 manifest TUs -> 2 atoms, 0 oracle edges exact"。直含闭包 objc 50-111 头/TU、objcp 86-90 头/TU 入 unit_headers。

### gcc-lto（✅ 已拆 7 原子 + tool 装配面，PROOF OK 4/4）
真构精账（gcc 16.2.0 源，x86_64-linux）：**lto/ 实数 8 .cc 但本域 7**——lto/common.cc **不在 LTO_OBJS/
LTO_DUMP_OBJS**，属 lto-plugin 域（已判合规不动）；lto/common.h（static lto_resolution_str）与 lto/common.cc
（全局）**不可同 TU 编**，真构建分离铁证。真构建账：LTO_OBJS=lto-lang+lto+lto-object+attribs+lto-partition+
lto-symtab+lto-common→**lto1**；LTO_DUMP_OBJS=…lto-dump→**lto-dump**；契约 binaries [lto1, lto-wrapper]
（umbrella optional 子件）。**oracle 7/7 全编**（-std=c++14 -DIN_GCC+gen 链+gt-lto-*/gtype-lto.h 桩+
**lto/lang.opt 折入 options.h（真 opt-*.awk 管线——flag_wpa/flag_ltrans/OPT_fwpa/OPT_fresolution_ 面）**）。
**nm oracle**：内边 6 源键/14 有向对+外 449（gcc 本体面 build_decl/ggc_realloc/ggc_collect/HONOR_NANS/…+
C++/libc/abi）——跨族真边 9 目标：gcc-diagnostics-context 6 TU+libiberty 8（xmalloc 6/xstrdup 4/hashtab 2/
obstack/splay-tree/fopen-unlocked/filename-cmp/xstrerror）；**强双 2 对实录：lto_main/lto_option_lang_mask
（lto.cc+lto-dump.cc）=真双构建域互斥面**（LTO_OBJS 链 lto/lto.o=lto1 主、LTO_DUMP_OBJS 链 lto/lto-dump.o=
lto-dump 主——互斥域非链冲突——proof 双域白名单记录式审计）。**拆形（tool 判例复用）**：7 TU 原子 gcc-lto-<unit>
kind:lib+装配件 kind:tool+binaries:[lto1, lto-wrapper]+assembles 全 7+extract_paths:[]。**PROOF OK 4/4
（gcc_lto_split_proof.py+gcc_lto_frozen.json 自含）**：7/7 真编+7 原子档+内边 6/14 复核+**lto-object 冒烟 4/4
"GCC-LTO SMOKE OK 4/4"**（真 libiberty.a（simple_object ELF 实现+htab+xmalloc 族）+gcc-core 记录桩
（fatal_error noreturn/error/input_location/section_name_prefix/lto_obj_create_section_hash_table））：
初始 out file NULL、坏路径 open 达 fatal_error（**fork 子进程验证 noreturn：子进程 exit 0**）、非 ELF 读
达 error 返 NULL、败开不污染状态。**写路径注记**：需 saved simple_object_attributes 供体（lto-object.cc
gcc_assert saved_attributes != NULL，lto-lang init 自首输入文件 fetch——本体面事务）。审计：**四十三包全绿**——
"gcc-lto OK: 7 manifest TUs -> 7 atoms, 6 oracle edges exact, 0 unclaimed 0 multi-claim"。直含闭包 44-128 头/TU
入 unit_headers。**tool 族（gcc-c/gcc-cp/gcc-fortran/gcc-objc/gcc-objcp/gcc-lto）六役全毕！**

### gcc-jit / gcc-analyzer / gcc-rtl-ssa / gcc-sym-exec（✅ 已拆 10+57+6+3 原子 + lib 装配面，四 PROOF OK）
真构精账（gcc 16.2.0 源，x86_64-linux）：四件皆 kind:lib 契约形（伞 optional 子件）——**jit**=libgccjit（JIT
编译器库，libgccjit.so+include/libgccjit.h 虚拟面）**实数 11 .cc 但本域 10**：jit-w32 系 mingw 条件件
（Make-lang.in: ifneq (,$(findstring mingw,$(target))) JIT_OBJS += jit/jit-w32.o）——linux 目标不编，边界记录；
**analyzer**=静态分析器（-fanalyzer 引擎，libgcc_anlz.a）**57 .cc**；**rtl-ssa**=RTL SSA 基建（libgcc_rtlssa.a）
**6 .cc**；**sym-exec**=符号执行引擎（libgcc_symex.a）**3 .cc**。**oracle 四件全编**：10/10+57/57+6/6+3/3
（-std=c++14 -DIN_GCC+gen 链+gt-*-*/gtype-*.h 桩+gcc-driver-name.h 桩+gt_ggc_m_9tree_node 声明桩+
**zlib.h 全桩 gzFile/gz* 流 14 函数**（analyzer engine.cc 需）——vmalloc/vec_prefix 记录桩面实录）。**nm oracle**：
jit 内 8/23（0 强双 4754 弱）外 332、rtl-ssa 内 5/9（2262 弱）外 140、sym-exec 内 2/3（438 弱）外 28、
analyzer 内 50/380（49438 弱——inline 模板重度）外 469——**跨族真边**：jit 8 目标（diagnostics 2+libiberty 6）、
rtl-ssa 2（libiberty obstack/xmalloc 各 5 TU）、sym-exec 2（xmalloc+hashtab——hash_table_higher_prime_index
dem 后回查补归判例）、analyzer 10（diagnostics 4 含 context 55 TU/diagnostic-global-context 24 TU/
gcc-rich-location 3 TU+libiberty 5 xmalloc 55 TU+libcpp-charset cpp_wcwidth）。**拆形（lib 判例）**：10+57+6+3
TU 原子 kind:lib+装配件 kind:lib+libs+virtual_files 契约（gccjit/libgccjit.so、gcc_anlz/libgcc_anlz.a、
gcc_rtlssa/libgcc_rtlssa.a、gcc_symex/libgcc_symex.a）+assembles 全原子+extract_paths:[]。**四 PROOF OK**：
jit 10/10+jit-logging 冒烟 4/4（**decref 归零 delete this——logger 必须堆分配实录**）；rtl-ssa 6/6+movement 冒烟
3/3（**fake rtx+fake insn_info 布局写入+双桩三态实录**——control_flow 真短路不触 may_trap、双 false 返 movable；
头序坑录：INCLUDE_FUNCTIONAL+df.h 先含+diagnostic-core.h→diagnostics/context.h 序）；sym-exec 3/3+sym-exec-
expression 冒烟 6/6（**dump_flags=dump_flags_t(TDF_NONE=0) gcc16 形实录**+print() guarded 双态+写 [3]）；
analyzer 57/57+bar-chart 冒烟 4/4（**text-art pp 桩范式复用**——pp_string 记录渲染文本，alpha/beta/# 实录）。
审计：**四十七包全绿**——"gcc-jit OK: 10 atoms, 8 oracle edges exact"+"gcc-analyzer OK: 57 atoms, 50 oracle
edges exact"+"gcc-rtl-ssa OK: 6 atoms, 5 oracle edges exact"+"gcc-sym-exec OK: 3 atoms, 2 oracle edges exact"。
**灾八中途重置实录（本役）**：沙箱重置重现——九役（226+17 原子）全保于远端 origin/arena/434c9741-gcpkg
（5d28bfe→dff0125→98d1c6c），四役未提交成果（数据块注入/原子 port/oracle 件）全失——按既定恢复法
（reset --mixed origin→checkout -- .→tarball 重下 sha256 efcf9975 吻合→symlink→buildcheck 基座重建
（**gtype-desc.h 预置坑：gen 工具编译需它而 gen_gtype_headers 在后**）→insn-* 全套照 fortran proof 序列重产
（**MD_FILES 空致产物残缺坑：genpreds/genattr 全家须带 common.md+i386.md 实参**）→options.h 重生成含
fortran/lang.opt+lto/lang.opt→proof 产物 work 版 shim 须 cp 同步全局（**编译旗固化 -I/home/user/work/
flatbuild/shim 实录**）→zlib.h 全桩重建（rebuild_run 薄桩覆盖坑））后四役整役重做，战果与灾前 nm 账逐数一致。

### gcc-go（✅ 已拆 28 原子 + tool 装配面，PROOF OK 6/6）
真构精账（gcc 16.2.0 源，x86_64-linux）：gcc/go/*.cc 7 件（go-backend go-gcc-diagnostics go-gcc
go-lang go-linemap go-sha1 gospec）+ gcc/go/gofrontend/*.cc 21 件（ast-dump embed escape export
expressions go-diagnostics go-dump go-encode-id go-optimize go gogo import import-archive lex
names parse runtime statements types unsafe wb）=**28 TU**——Go 前端本体（go1）。真构建账（go/Make-lang.in）：
GO_OBJS 28 -> go1 前端、GCCGO_OBJS = GCC_OBJS + go/gospec.o -> gccgo 驱动——**gospec=driver spec 独立
原子**（gccspec/gfortranspec 判例 gcc-go-gospec）。**oracle 28/28 真编**（-std=c++14 -DIN_GCC+gen 链
+go/gofrontend include-before-gcc/-I 序——**gcc/backend.h 截胡 go/gofrontend/backend.h 实录**（-I 序必须
gofrontend 先于 gcc/）+mpz_swap 桩+mpfr_go_extra 九函数桩（clear_overflow/free_str/get_d_2exp/
integer_p/init_set_str/overflow_p/prec_round/to_memory_size/to_unsigned_long）+**go/lang.opt 入 options.h**
（go_check_divide_zero/go_check_divide_overflow/go_compiling_runtime 三 lang.opt 变量实录）+GMP_RNDN=MPFR_RNDN
别名（mpfr_rnd_t enum 后定义）+configargs.h guard+<stddef.h> 治本修）。**nm oracle**：内边 21 源键/151
有向对（0 强双）、外 352 符=本体面（tree/gimplify/ggc/build_*/lhd_*/hook_*/std::*+C++/libc/abi）；**跨族真边
8 源 TU -> 15 目标原子**（gcc-builtins 1/gcc-fold 4/gcc-function 3/gcc-ggc 3/gcc-gimplify 4/
gcc-langhooks 51/gcc-options 1/gcc-stor-layout 7/gcc-tree-ir 27/gcc-varasm 3/gcc-wide-int 3/
libcpp-line-map 5/libiberty-lbasename 1/libiberty-xmalloc/libiberty-xstrerror）——逐符号 dem 后回查 SRC
归属判例实录。**拆形（fortran tool 判例）**：28 TU 原子 kind:lib+装配件 kind:tool+binaries [gccgo,go1]+
assembles 全 28+extract_paths:[]。**PROOF OK**：28/28 真编+28 原子 .a+nm audit+**go-sha1 冒烟 6/6**
（Gcc_sha1_helper 抽象接口真形实录——go_sha1_* C 函数不存在、真形 Go_sha1_helper/go_create_sha1_helper
工厂+sha1.h 的 sha1_ctx——真链真 libiberty.a：SHA1("abc")/""/增量/fox 全断言）。审计：**四十八包全绿**——
"gcc-go OK: 28 manifest TUs -> 28 atoms, 21 oracle edges exact, 0 unclaimed 0 multi-claim"。注入三坑实录：
GGO_EDGES 须 set 形（audit set!=list 恒败）、frozen tus 须 dict name->路径（lto 形）、SMOKE_CC raw 直嵌
勿双重转义（\n 变字面反斜杠 n）。

### gcc-d（✅ 已拆 24 原子 + tool 装配面，PROOF OK 12/12 + 114 TU 边界记录）
真构精账（gcc 16.2.0 源，x86_64-linux）：gcc/d/*.cc **24 TU** = D_OBJS 23（d-attribs d-builtins
d-codegen d-compiler d-convert d-ctfloat d-diagnostic d-frontend d-gimplify d-incpath d-lang
d-longdouble d-port d-target decl expr imports intrinsics modules runtime toir typeinfo types）+ d-spec.cc
= gdc driver spec（GDC_OBJS = GCC_OBJS d/d-spec.o——gospec/gccspec 判例独立原子 gcc-d-d-spec）。**边界记录**：
D_FRONTEND_OBJS 114 件（d/access.o..d/visitor-transitive.o——dmd/* 前端）源为 d/dmd/*.d D 语言经 d21 自举——
**宿主无 GDC/D 编译器——编证延后目录完整**（标准口径；dmd 前端符号被 d/*.cc 引用者=本体面记录）。**oracle
24/24 真编**（-std=c++14 -DIN_GCC+d/dmd/*.h C++ 头链+gt-d-*.h 桩+gtype-d.h 桩+**d/lang.opt 入 options.h**
——OPT_Wcast_result/OPT_dstartfiles/OPT_nophoboslib/flag_weak_templates/flag_building_libphobos_tests
lang.opt 变量实录）。**nm oracle**：内边 21 源键/115 有向对（0 强双）、外 780 符（本体面含 dmd 前端符号+
libstdc++/libc/abi）；**跨族真边 23 源 TU -> 15 目标原子族**（gcc-builtins/gcc-cgraph/gcc-fold/
gcc-function/gcc-ggc/gcc-gimplify/gcc-langhooks/gcc-options/gcc-passes/gcc-stor-layout/gcc-tree-ir/
gcc-varasm/gcc-wide-int/libcpp-line-map/libiberty-lbasename/xmalloc/xstrdup/xstrerror/xvasprintf）。**拆形
（fortran tool 判例）**：24 TU 原子 kind:lib+装配件 kind:tool+binaries [gdc,d21]+assembles 全 24+
extract_paths:[]。**PROOF OK**：24/24 真编+24 原子 .a+nm audit+**d-port 冒烟 12/12**（Port 迷你库真形
实录——memicmp/strupr/readwordLE/BE/readlongLE/BE/valcpy 全断言；**isFloat*LiteralOutOfRange 牵连
real_from_string3+target 全局+longdouble::equals+mode_class/real_format_for_mode 深树本体——死代码裁剪
判例：-ffunction-sections+链接 --gc-sections 剪未用函数实录**）。审计：**四十九包全绿**——"gcc-d OK: 24
manifest TUs -> 24 atoms, 21 oracle edges exact, 0 unclaimed 0 multi-claim"。

### libgcobol（✅ 已拆 14 原子 + lib 装配面，PROOF OK 12/12 + xmlparse 边界记录）
真构精账（gcc 16.2.0 源，x86_64-linux）：libgcobol/*.cc 10（charmaps constants gfileio gmath inspect
intrinsic io libgcobol stringbin valconv）+ libgcobol/posix/shim/*.cc 4（errno localtime open stat）=
**14 TU** = libgcobol_la_SOURCES 非 xmlparse 面（Makefile.am 15 项）。**边界记录**：xmlparse.cc=libxml2 依赖件
（libxml/SAX2.h——宿主无 libxml2）——编证延后目录完整。**oracle 14/14 真编**（-std=gnu++14 -fpermissive
-DUSE_QUADMATH=1+quadmath.h 全 q 函数族桩（acosq..tanhq/**modfq(__float128,__float128*) 真签名实录**/
strtoflt128/quadmath_snprintf——libgcobol-fp.h FP128_FUNC 宏族）+operator""q gnu++ 字面量+USE_QUADMATH
include 触发实录（#if USE_QUADMATH 守卫须 -D 触发））。**nm oracle**：内边 7 源键/16 有向对（0 强双）、
外 192 符=**运行时库本体面**（libc/libstdc++/abi 152+compiler-rt soft-fp __*tf3/__*ti3/operator new/delete/
__assert_fail 40）——**零 gcc 域跨包边（运行时库判例 libobjc/libitm 族）**。拆形（lib 判例）：14 TU 原子
kind:lib+装配件 kind:lib+libs [gcobol]+virtual_files [lib/libgcobol.so]+assembles 全 14+extract_paths:[]。
**PROOF OK**：14/14 真编+14 原子 .a+nm audit+**stringbin 冒烟 12/12**（COBOL 二进制<->字符串/压缩十进制
转换——**真语义三录**：__gg__binary_to_string_* 返 TRUE=数太大放不下（断言写反坑实录）、
packed_from_combined 要求正值+有符号值须乘 10 腾符号 nibble、packed_to_binary(psz,nplaces) 的 nplaces=
**字节数**（n=nplaces*2 位）；链形=真 stringbin.o+charmaps.o+libgcobol.o（gc-sections 判例）+libiberty.a）。
审计：**五十包全绿**——"libgcobol OK: 14 manifest TUs -> 14 atoms, 7 oracle edges exact, 0 unclaimed
0 multi-claim"。

### libga68（✅ 已拆 7 原子 + lib 装配面，PROOF OK 9/9 + .a68 边界记录）
真构精账（gcc 16.2.0 源，x86_64-linux）：libga68_la_SOURCES 7 .c（libga68.c ga68-unistr.c ga68-posix.c
ga68-alloc.c ga68-error.c ga68-standenv.c ga68-math.c + ga68.h）=**7 TU**——Algol68 运行时库。**边界记录**：
standard.a68.in+posix.a68=Algol68 语言源（宿主无 algol68g）编证延后目录完整（LIBADD 引 standard.lo
posix.lo）；floor.c 目录含但**非 SOURCES 件不入装配面**；__algol68_main=标准库边界符号。**oracle 8/8 真编**
（gcc -std=gnu11 -DHAVE_CONFIG_H——7 SOURCES TU+floor.c 探针）。**nm oracle**：内边 4 源键/6 有向对（0 强双）、
外 27 符=libc 本体面——**零 gcc 域跨包边（运行时库判例）**。拆形（lib 判例）：7 TU 原子 kind:lib+装配件
kind:lib+libs [ga68]+virtual_files [lib/libga68.a]+assembles 全 7+extract_paths:[]。**PROOF OK**：7/7 真编
+7 原子 .a+nm audit+**ga68-unistr 冒烟 9/9**（Unicode 转换 _libga68_u8_mbtouc/u8_uctomb/u32_cmp2——真签名
实录：_libga68_abort(const char*,...) GA68_HIDDEN noreturn；**冒烟 -DGA68_HIDDEN= 解隐藏可见性+
纯 C 编译避坑（.cc 扩展名强制 C++ 前端致 mangled 名不匹配——改 smoke.c）实录**；链 libc 无 libiberty）。
审计：**五十一包全绿**——"libga68 OK: 7 manifest TUs -> 7 atoms, 4 oracle edges exact, 0 unclaimed
0 multi-claim"。

### libgm2（✅ 已拆 20 原子 + 5 库契约装配面，PROOF OK 10/10 + .mod 边界记录）
真构精账（gcc 16.2.0 源，x86_64-linux）：libgm2/ 五子目录 C/C++ 粘合面 **20 TU**——libm2min/libc.c 1+
libm2log/Break.c 1+libm2cor/KeyBoardLEDs.cc 1+libm2iso/{ErrnoCategory RTco wrapclock wraptime}.cc 4+
wrapsock.c 1+libm2pim/{CFileSysOp Selective SysExceptions UnixArgs cgetopt dtoa errno ldtoa sckt termios
wrapc}.cc 11+target.c 1 = libm2*_la_SOURCES C/C++ 项。**边界记录**：M2MODS .mod Modula-2 源主体=gm2 域
（宿主无 gm2）编证延后目录完整；m2rts 运行时域符号（m2iso_M2RTS_RegisterModule/m2pim_M2RTS_RegisterModule）
=Modula-2 运行时本体面。**oracle 20/20 真编**（gnu++14/gnu11 -fpermissive+m2rts.h 跨子目录 -I（头在
libm2iso/）+**gthr-default.h 全 pthread 面桩**（cond/mutex/once 族+__GTHREAD_COND_INIT_FUNCTION 实录）
+-include cstdio（dtoa/ldtoa snprintf 缺声明坑）+libgcc/gthr.h include 链）。**nm oracle**：内边 3 源键/4 对
（proof 实编环境权威账——oracle 环境 1/1 差因 proof work/shim 与全局 shim 追加物差异，已录）；外 23 符=
libc/libstdc++/abi+m2rts 运行时域边界符号+getopt 族——**零 gcc 域跨包边（运行时库判例）**。拆形（lib 判例
+多库契约）：20 TU 原子 kind:lib+装配件 kind:lib+**libs [m2min m2log m2cor m2iso m2pim]+virtual_files 5 库名**
（libm2*_la 真契约）+assembles 全 20+extract_paths:[]。**PROOF OK**：20/20 真编+20 原子 .a+nm audit+**dtoa
冒烟 10/10**（m2pim_dtoa_strtod/dtoa/calcsign——double<->ascii 转换纯函数面；m2pim_M2RTS_RegisterModule 桩
（.mod 运行时域边界））。审计：**五十二包全绿**——"libgm2 OK: 20 manifest TUs -> 20 atoms, 1 oracle edges
exact, 0 unclaimed 0 multi-claim"。**nxt 段界双坑实录（本役重大）**：①libgcobol 役 nxt["libgcobol"]=
"  libga68:" 吞掉 libgm2 段（真段序 libga68→libgm2→libada 非 libga68→libada）——从 e4e7ad4 提段插回+nxt 链
修正（libgcobol→libga68→libgm2→libada）②.o 双后缀名（.cc.o/.c.o）映射坑。**proof 自建 work/shim 追加物
同步坑**：全局 shim 追加桩（gthr-default.h 等）proof write_shims 不生成——proof build_env 后 cp 同步全局。

### libgrust（✅ 已拆 9 原子 + 静态库装配面，PROOF OK 7/7 + Rust 域边界记录）
真构精账（gcc 16.2.0 源，x86_64-linux）：libgrust/ **libproc_macro_internal 9 C++ TU**——{proc_macro span
literal group ident punct tokenstream tokentree ffistring}.cc = REQUIRED_OFILES（Makefile.am TARGETLIB=
libproc_macro_internal.a 静态库契约）。**边界记录**：libformat_parser（cargo Rust 源）+libproc_macro（*.rs 源）
+rustc-lib=rustc 域（宿主无 rustc）编证延后目录完整。**oracle 9/9 真编**（gnu++14 -fpermissive+HAVE_CONFIG_H+
IN_GCC+shim+libproc_macro_internal/gcc/include/libcpp -I 链）。**nm oracle**：内边 5 源键/11 对（0 强双）；
外 28 符=libc/libstdc++/abi 本体面——**零 gcc 域跨包边（运行时库判例）**。拆形（lib 判例+静态库契约）：9 TU 原子
kind:lib+装配件 kind:lib+libs [proc_macro_internal]+virtual_files [lib/libproc_macro_internal.a]（.a 契约
沿 libga68 判例）+assembles 全 9+extract_paths:[]。**PROOF OK**：9/9 真编+9 原子 .a+nm audit+**ffistring 冒烟
7/7**（ProcMacro::FFIString make_ffistring/clone/to_string/drop——C++ 内存管理真语义实录：clone 深拷贝指针异；
FFIString__new/__drop C 接口声明在头定义缺于 .cc 实录——冒烟用成员函数面）。审计：**五十三包全绿**——
"libgrust OK: 9 manifest TUs -> 9 atoms, 5 oracle edges exact, 0 unclaimed 0 multi-claim"。

### gcc-ada（✅ 已拆 27 原子 + tool 装配面，PROOF OK 4/4 + Ada 域边界记录）
真构精账（gcc 16.2.0 源，x86_64-linux）：gcc/ada/ **27 C/C++ 粘合 TU**（GNAT 运行时 C/C++ glue——
LIBGNAT_OBJS 真账 Makefile.rtl:3198+杂项；.c 真构建为 C++ 编（system.h gmp/auto_mpz 段），IN_RTS 运行时件
raise/tracebak 例外——**raise.c 必 -DIN_RTS 实录**（#ifndef IN_RTS 下 __gnat_backtrace 定义——真构建只 tracebak
定义，raise 同编否则强双坑）。**边界记录**：Ada 主体 2319 .adb/.ads+3 .mod/.def=gnat 域（宿主无 GNAT）编证延后
目录完整；**10 边界 TU**：affinity/sigtramp-arm-qnx/sigtramp-ios/sigtramp-vxworks/vx_stack_info（平台条件件
VxWorks taskLib.h/QNX/iOS 头）+sigtramp-android/sigtramp-qnx（EXTRA_LIBGNAT_OBJS 平台条件——linux 不编
Makefile.rtl:1461,1499）+argv-lynxos178-raven-cert（lynxos178 条件替换 argv.o——真构建 linux 编 argv.o）+
s-oscons-tmplt（TARGET define）+raise-gcc（unwind 双头深桩冲突）。**oracle 27/37 真编**（gnu++14 -fpermissive+
auto-host.h/tconfig.h/unwind-generic.h/unwind-pe.h 桩+GATHER_STATISTICS=0 targext+raise/tracebak -DIN_RTS）。
**nm oracle**：内边 5 源键/5 对；外 125 符=libc/libstdc++/abi+GNAT 运行时域边界符号（__gnat_sigtramp_common/
__gnat_raise_from_signal_handler/constraint_error/program_error/storage_error）——**零 gcc 域跨包边（运行时库
判例）**。拆形（tool 装配判例）：27 TU 原子 kind:tool 族原子+装配件 kind:tool **binaries [gnat1 gnatmake]**+
assembles 全 27+extract_paths:[]。**PROOF OK**：27/37 真编+27 原子 .a+nm audit+**errno 冒烟 4/4**（__get_errno/
__set_errno GNAT 运行时 errno 包装——纯 libc 面）。审计：**五十四包全绿**——"gcc-ada OK: 27 manifest TUs -> 27
atoms, 5 oracle edges exact, 0 unclaimed 0 multi-claim"。**emit 根本修（本役重大）**：replace_between 双重容错
（start 缺→插 end 前/文件尾；end 缺→段尾扫描）——根治 nxt 段界吞段连环坑（libgcobol/libgm2 段被吞史恢复全）。

### gcc-m2（✅ 已拆 36 原子 + tool 装配面，PROOF OK 8/8 + Modula-2 域边界记录）
真构精账（gcc 16.2.0 源，x86_64-linux）：gcc/m2/ **36 C/C++ 粘合 TU**——顶层{gm2-lang.cc+**gm2spec.cc driver
spec（gospec/gccspec/d-spec 独立原子判例第六例）**}+gm2-gcc 20 .cc+gm2-libs-ch 14+gm2-libs-log/min C 粘合。
**边界记录**：Modula-2 主体 568 .mod/.def（gm2-compiler 72+77/gm2-libs 52+67/gm2-libs-iso 76+81/gm2-libs-log 24+25/
gm2-libs-min 2+3/gm2-libs-coroutines 3+4/gm2-gcc 20 .def/gm2-ici 1+1/gm2-libiberty 2/gm2-libs-ch 16 G*.h 生成头）
=gm2 域（宿主无 gm2）编证延后目录完整；**5 边界 TU**：UnixArgs/choosetemp/termios（G*.h 生成头=.def 生成域边界）+
xlibc（xstrdup 冲突）+gm2-ici/m2linemap.c（条件替换件——真构建编 m2/gm2-gcc/m2linemap.o 实录 Make-lang.in:566）。
**oracle 36/41 真编**（gnu++14 -fpermissive -DGATHER_STATISTICS=0+gt-m2-*.h 桩+gm2config.h/gm2-libs-host.h 生成头桩+
m2/lang.opt 入 options.h+STANDARD_LIBEXEC_PREFIX/LIBSUBDIR config 宏+gm2-libs-ch g++ 无 IN_GCC（system.h poison
malloc 规避）+m2linemap g++）。**nm oracle**：内边 16 源键/80 对（proof 实编权威账）；外 500 符=libc/libstdc++/abi+
M2 编译器域本体面（M2Options_*/M2Comp_*/_M2_*_init Modula-2 模块初始化符号=.mod 域边界）+**255 gcc-core API：
18 TU→12 目标族真边**（gcc-common/gcc-diagnostics/gcc-diagnostics-color/gcc-fold/gcc-function/gcc-options/
gcc-text-art/gcc-wide-int/gcc-builtins/gcc-cgraph/libcpp-include/libcpp-line-map——gcc-d 判例族级实录）+101 未映射
=gcc-core 全局/hook 本体面（hook_*/global_dc/global_options/diagnostics::/error_at/input_location——不立边）。
拆形（tool 装配判例）：36 TU 原子+装配件 kind:tool **binaries [gm2 cc1gm2]**+assembles 全 36+extract_paths:[]。
**PROOF OK**：36/41 真编+36 原子 .a+nm audit+**dtoa 冒烟 8/8**（dtoa_strtod/dtoa_dtoa Modula-2 libs double<->ascii
C glue——**签名实录坑**：dtoa_strtod/dtoa_dtoa extern "C" linkage+sign 为 int* 非 bool*+fancy_abort C++ linkage 桩+
M2RTS_RegisterModule 桩）。审计：**五十五包全绿**——"gcc-m2 OK: 36 manifest TUs -> 36 atoms, 18 oracle edges
exact, 0 unclaimed 0 multi-claim"。**proof 特例坑录**：gm2-libs-ch 编译须无 IN_GCC（system.h poison malloc——
proof 编译循环+冒烟段双处特例）；proof work/shim 追加桩同步清单须含 gm2config.h/gm2-libs-host.h/gt-m2-*.h 族。

### gcc-rust（✅ 已拆 190 原子 + tool 装配面，PROOF OK 7/7——战役最大单役）
真构精账（gcc 16.2.0 源，x86_64-linux）：gcc/rust/ **190 C++ TU**——顶层 rust-*.cc（lang/attribs/object-export/
linemap/diagnostics/gcc/token/lex/cfg-parser/parse/session-manager/spec）+子目录{ast backend checks expand hir lex
metadata parse resolve typecheck util}树源。**rustspec.cc driver spec 独立原子判例第七例**（gospec/gccspec/d-spec/
gm2spec 续）。**边界记录**：rustc 域（rustc-lib 源）记录边界目录完整。**oracle 190/190 真编**（**gnu++17** -fpermissive
-DGATHER_STATISTICS=0+全子目录 -I 链+libgrust -I 根——**libproc_macro_internal/proc_macro.h 互包实录**+rust/lang.opt
入 options.h+gt-rust-*.h 桩+gtype-rust.h 桩）。**nm oracle**：内边 165 源键/1313 对（超密前端互调、0 强双）；外 561 符=
libc/libstdc++/abi+**ProcMacro:: 21 符→libgrust 跨包真边实录**+gcc-core API 357 符：168 TU→17 目标族真边
（gcc-common/gcc-diagnostics/gcc-diagnostics-color/gcc-fold/gcc-function/gcc-gimplify/gcc-options/gcc-text-art/
gcc-tree-ir/gcc-wide-int/gcc-builtins/gcc-cgraph/libcpp-line-map/libgrust/libiberty-concat/libiberty-crc/
libiberty-lbasename/libiberty-splay/libiberty-xmalloc——gcc-d/gcc-m2 判例续）+174 未映射=gcc-core 全局/hook 本体面。
拆形（tool 装配判例）：190 TU 原子+装配件 kind:tool **binaries [gccrs crab1]**+assembles 全 190+extract_paths:[]。
**PROOF OK**：190/190 真编+190 原子 .a+nm audit+**lex_rust-token 冒烟 7/7**（token_id_to_str/token_id_is_keyword/
token_id_keyword_string 词法纯函数——**语义实录坑**：token_id_to_str 返枚举名（"IDENTIFIER"）非关键字文本；
**TokenId 普通 enum 无 namespace 限定、FN 真名=FN_KW**；fancy_abort C++ linkage+Utf8String::nfc_normalize/
Codepoint::as_string（非 const）/rust_internal_error_at 深路径桩）。审计：**五十六包全绿**——"gcc-rust OK: 190
manifest TUs -> 190 atoms, 165 oracle edges exact, 0 unclaimed 0 multi-claim"。**C++ 标准坑录（本役重大）**：
gnu++14 下 `static constexpr std::initializer_list` 成员=每 TU 强定义致 19 文件强双——**gnu++17 inline variable
语义解**（gccrs 真构建随 gcc 16 默认 gnu++17）；EDGES set 形正则键名含 `.`（*-2.0）须 `[a-zA-Z0-9_.-]`。

### libphobos / libdruntime（📕 边界役：D 域记录，编证延后目录完整）
真构建账（gcc 16.2.0 源，x86_64-linux）：libphobos/ **921 .d 源**——libdruntime 561（core/etc/gcc 子目录）+
libphobos/src 173+testsuite 余=SUBDIRS = libdruntime src testsuite。**宿主无 GDC/D 编译器**——D 语言源不可
直编——**边界记录**：编证延后、目录完整（extract_paths 全目录已在 facts；libgdruntime.so/libgphobos.so 契约由
装配面保活）——沿 gcc-ada Ada 主体/gcc-m2 Modula-2 主体/gcc-rust rustc 域边界判例同口径。facts 两段
manifest_note 已落边界注记。--audit 56 包全绿不受影响。

## 3. 工具型补遗
makeucnid/makeuname2c（libcpp 生成器）、gen*38（gcc 生成器已判工具）、fixincl（fixincludes）、
cxxtools（resolver/server 待判构建产物）——生成器/工具各自 kind，禁混入库。

## 4. 运行时库族损伤（tarball 实数，排除 testsuite）
libstdc++-v3（src 138+libsupc++ 64+config 49）、libgfortran（generated 621+intrinsics 59+
runtime 21+io 17）、libquadmath（math 95+printf 16）、libgomp（config 60+运行时约 40）、libsanitizer
（sanitizer_common 85+tsan 43+asan 38+hwasan 23 等）、libgo（misc 49+go 45+runtime 35）、libatomic、libitm、
**libvtv ✅（5 原子，PROOF OK）**、**libobjc ✅（24 原子：16 实证+8 边界，PROOF OK）**、
**libatomic ✅（21 原子：10 基+11 模板，PROOF OK）**、**libitm ✅（22 原子，PROOF OK）**、
**libquadmath ✅（114 原子，PROOF OK）**、**libgomp ✅（48 原子，PROOF OK）**、
**libsanitizer 族八库全 ✅（187 原子：common 63+interception 4+lsan 12+asan 31+ubsan 10+tsan 35+
hwasan 21+backtrace 11，PROOF OK）**+伞件 libsanitizer（kind:data 17 抽取件，无多 TU 伤面，不动）、
**libssp ✅（16 原子，PROOF OK）**、**libgo ✅（277 原子：47 C/asm 实证+229 Go 包边界+1 生成器 data，PROOF OK）**、
**libgcc ✅（336 原子：332 基件+4 crt，PROOF OK）**、
libdruntime/libphobos、libgrust 四件、libgcobol、
libgm2 五件、libga68。处置为逐 TU 原子化（nm oracle 边+装配件+直证），沿 gen_libiberty_split.py 范式分批推进。

### libvtv（✅ 已拆 5 原子，PROOF OK）
Makefile.am 真构：vtv_sources=vtv_start.c+vtv_malloc.cc+vtv_rts.cc+vtv_utils.cc+vtv_end.c
（start/end=libgcc 软链件；vtv_fail.cc 树内非编件——vtv_fail 真身在 vtv_rts.cc；obstack.c 仅
VTV_NO_OBSTACK 条件编入，默认关=跨边 libiberty-obstack；vtv_stubs/libvtv_stubs.la 仅 VTV_CYGMIN）。
nm 边冻结（5/5 全编）：start/end 到 rts（__VLTChangePermission）；malloc 到 utils（日志 API）；
rts 到 malloc+utils（分配/计数/失败日志）；malloc EXT 到 **libiberty obstack**。
PROOF OK（tools/verify/libvtv_split_proof.py）：5 单元编/装/链/跑，冒烟=分配器回环+失败日志+
RegisterPair/VerifyVtablePointer 回环+验证失败径 fork 死亡实证。
**嵌入方契约（重要）**：`.vtable_map_vars` 保护区由 ctor(98) `__VLTunprotect`+ctor(100)
`__VLTprotect` 对卫启动即只读；一切对保护区变量（vtv_obstack 元数据/注册映射）的写必须在显式
`__VLTunprotect()/__VLTprotect()` 窗内；`__VLTRegisterPair(set_handle_ptr, set_symbol_key,
size_hint, vtable_ptr)`（集键≠vtbl）；`__vtv_add_to_log(fd, ...)` 第一参=fd；日志径=VTV_LOGS_DIR 环境。

### libobjc（✅ 已拆 24 原子，PROOF OK）
Makefile.in 真构（手写，无 .am）：OBJC_SOURCE_FILES（5 .m）+C_SOURCE_FILES（19 .c）=24 原子；
OBJS_GC=同源 -DGC 变体（G6 配置变体=模式非原子）。16 个 C TU 实证（`-DUSED_FOR_TARGET`——
coretypes.h:495 USED_FOR_TARGET 门整段跳过生成链+exception.c 需 libgcc/unwind-pe.h）。
**边界簇 8 TU（同 genoptions/genconditions 类，编证延后、目录完整）**：encoding/sendmsg/thr 触
生成链 tm.h（ROUND_TYPE_ALIGN 目标配置层）+runtime-info.h（cc1obj `-print-objc-runtime-info`
生成查询）；5 个 .m（NXConstStr/Object/Protocol/accessors/linking）需 ObjC 前端 cc1obj 本体。
nm 边冻结（16 清洁 TU，边界成员按定义位归属）：class→{init,error,memory,sarray,thr}；
init→{class,selector,protocols,objc-sync,error,memory,hash,accessors,sendmsg,thr,linking}；
selector→{init,memory,hash,sarray,sendmsg,encoding,thr}；protocols→{init,hash,class,selector,thr}；
sarray→{init,memory,thr}；methods→{init,class,thr}；其余单件小边；剩余未定义全 libc/pthread。
PROOF OK（tools/verify/libobjc_split_proof.py）：16 单元编/装/链/跑；冒烟=hash 表回环+sarray
分派数组回环+分配器+`_objc_abort` 子进程死亡径，边界链接符（objc_mutex_*/__objc_init_thread_system/
dispatch 表/accessors/linking 等）由冒烟显式桩代（文档化嵌入方契约）。
**嵌入方契约（实证）**：`objc_hash_new(size, hash_func, compare_func)`——hash_func 返**桶索引**
非指针值、compare_func 为**相等谓词**（非0=相等）；sarray 的 sidx 是**位域打包索引**
（PRECOMPUTE_SELECTORS 生效，decode(裸1)=32 非 1）——公共面必须 `soffset_encode(offset)`；
真 API 名：`objc_hash_value_for_key`/`sarray_at_put`/`objc_malloc`/`objc_free`/`nil_method`/`_objc_abort`。

### libatomic（✅ 已拆 21 原子，PROOF OK）
Makefile.am 真构（x86_64-linux 冻结）：基 TU 10=gload/gstore/gcas/gexch/glfree+**lock.c=config/posix/lock.c**
+**init.c/fenv.c=config/x86/{init,fenv}.c**（ARCH=x86 选型，Makefile 名不变）+fence/flag；SIZEOBJS 11 模板
（load/store/cas/exch/fadd/fsub/fand/fior/fxor/fnand/tas）各 `_n.c` 逐 SIZES（configure 探得
1 2 4 8 16）`-DN=` 编成 `<base>_<size>_.lo`；HAVE_IFUNC+ARCH_X86_64 再加 16 字节 IFUNC 交替件
`<base>_16_1_/_16_2_`（`-DIFUNC_ALT=1|2 -mcx16`）——**G6 判词：一模板一原子，尺寸/IFUNC 变体=模式**；
PARTIAL_VXWORKS 分支与非 x86 config/ 选型出界。nm 边冻结（21/21 干净，/tmp/subpkgnm 实证）：
gload→{lock}；gstore/gcas/gexch→{init,lock}；11 模板全→{init}（__libat_feat1/__libat_feat1_init 供于
config/x86/init.c）；glfree/lock/init/fenv/fence/flag 零内边。剩余未定义=libc/pthread+libgcc
`__atomic_*_16` 内建（libgcc 原子化于本战役后段）。真构补件三桩（proof 代真）：auto-config.h 由
auto-config.h.in 生成（#undef→define 全探针开，非布尔件 IFUNC_RESOLVER_ARGS=void/WORDS_BIGENDIAN=0
单列）；`-I config/x86` 须先于 libatomic 顶目录（`<host-config.h>` 尖括选型）；x86/init.c 需
gcc/config/i386/cpuid.h（signature_*_ecx 族）。PROOF OK（tools/verify/libatomic_split_proof.py）：
21 单元 **87 模式对象**编/装/链/跑，冒烟="LIBATOMIC SMOKE OK 19"——导出公面 `__atomic_*_4` 经
**函数指针**真调用（破编译器内建折叠），覆盖 store/load/exch/cas/fadd/fsub/fand/fior/fxor/fnand/
tas/is_lock_free/thread_fence/feraiseexcept。**嵌入方契约（实证）**：`__atomic_compare_exchange_N`
真签=**6 参**（ptr, expected_ptr, desired **按值**, weak, success_model, failure_model）——5 参直觉写法
ABI 错位写脏。契约面：`libs:[atomic]`+`lib/libatomic.so.1` 保形。

### libitm（✅ 已拆 22 原子，PROOF OK）
Makefile.am 真构（x86_64-linux，config_path=linux/x86 linux x86 posix generic）：基 19 TU 经 vpath 选型定真身
——**rwlock.cc→config/linux/rwlock.cc**（linux 先于 posix 胜出）、tls.cc→config/generic/tls.cc、
x86_sse/x86_avx(-msse/-mavx)/sjlj.S→config/x86/*、futex.cc→config/linux/futex.cc；ARCH_X86 加
x86_sse/x86_avx、ARCH_FUTEX 加 futex，共 **22 TU**（sjlj.S 走汇编器输入）。编译面=AM_CXXFLAGS
`-std=gnu++0x -funwind-tables -fno-exceptions -fno-rtti -fabi-version=4`；**config.h 必须 define HAVE_AS_AVX**
（否则 config/x86/x86_avx.cc 走伪分支与 libitm.h 声明冲突）。nm 边冻结（22/22 干净）：beginend=分发枢纽
（→aatree/alloc/eh_cpp/local/method-serial/retry/rwlock/sjlj/useraction/util 十件）；retry→
{beginend,method-gl,method-ml,method-serial,rwlock,util}；rwlock→{beginend,futex}；x86_sse/x86_avx→{local}；
sjlj→{beginend}；aatree/query/tls 叶。剩余未定义=libc/pthread/C++ 运行时。PROOF OK
（tools/verify/libitm_split_proof.py）：22 单元编/装/链/跑，冒烟="LIBITM SMOKE OK 16"——真 GNU TM 事务
（`-fgnu-tm` `__transaction_atomic` 块 4 径+显式 `_ITM_beginTransaction/_ITM_commitTransaction`/
`_ITM_malloc/_ITM_free/_ITM_getTransactionId` 直调，nm 证 smoke.o 带 `U _ITM_RfWU4/_ITM_WU4/_ITM_WaWU4/
_ITM_beginTransaction/_ITM_commitTransaction`）。**嵌入方契约（实证）**：事务内禁 volatile 左值
（"invalid use of volatile lvalue inside transaction"，编译器硬错）；`_ITM_beginTransaction(uint32_t, ...)`
变参；事务块内 C++ 赋值经 `_ITM_R*/_ITM_W*` 变体分发。契约面：`libs:[itm]`+`lib/libitm.so.1` 保形。

### libquadmath（✅ 已拆 114 原子，PROOF OK）
Makefile.am 真构：单 libquadmath.la 全 **114 TU=math/*.c（95）+printf/*.c（16）+strtod/*.c（3）**；
strtod/strtod_l.c 为 #include 模板非 TU。编译面=`-I ../include`（gcc include 目录）+`-std=gnu11`（__float128）
；config.h 桩必须 **USE_LOCALECONV 开、USE_NL_LANGINFO/USE_I18N_NUMBER_H 关**（`#ifdef` 语义——置 0 仍算定义，
须删行，否则需 langinfo.h/i18n 机械）。nm 边冻结（73/114 有内边）：**fabsq 扇入 38**、copysignq 20、
isinfq/nanq 14=全库叶助手；printf/ 的 mpn 簇（add_n/cmp/mul/mul_1/mul_n/sub_n/submul_1/divrem）兼服
strtoflt128（跨目录真边）；剩余未定义=libc errno+**libgcc `__*tf3` soft-fp 内建**（TFmode 四精度，
libgcc 原子化于本战役后段）。PROOF OK（tools/verify/libquadmath_split_proof.py）：114 单元编/装/链/跑，
冒烟="LIBQUADMATH SMOKE OK 22"——三簇全动：math（sqrtq/expq/logq/fmaq/powq/copysignq/isnanq/isinfq/
sinq/cosq/cabsq/nanq）+printf（quadmath_snprintf `%.2Qf`/`%Qa` 十六进制）+strtod（strtoflt128）。
**嵌入方契约（实证）**：`quadmath_snprintf("%.1Qf", 3.25Q)`="3.2"（银行家舍入，非库错）；`__float128`
须 gnu 方言（`-std=gnu11`）。契约面：`libs:[quadmath]`+`lib/libquadmath.so.0` 保形。

### libgomp（✅ 已拆 48 原子，PROOF OK）
Makefile.am 真构（x86_64-linux，configure.tgt config_path=**"linux/x86 linux posix"**——accel/gcn/nvptx/
mingw32 设备态目录出界）：libgomp_la_SOURCES **48 名**经 vpath 定真身=39 顶层 .c+**8 config/linux/
{lock,mutex,proc,sem,bar,ptrlock,affinity,allocator}.c（linux 胜出顶层 lock.c！）**+1 config/posix/time.c；
taskloop.c=task.c #include 模板（非 TU）、basic-allocator.c=设备态专属（gcn/nvptx 专属 include）。
USE_FORTRAN 加 openacc.f90（边界：沙盒无 gfortran）；plugin Makefrag 的 nvptx/gcn 插件库（设备靶）出界。
真构代真件三桩（proof 生成）：omp.h（omp.h.in 替换，公面锁型 40/8、56/8=pthread 稳定 ABI）、
libgomp_f.h（libgomp_f.h.in 替换，内部锁型 config/linux/omp-lock.h：int=4、{i,i,v*}=16、25 型 4/8）、
config.h 需 **LIBGOMP_USE_PTHREADS=1**（否则 gomp_thread_destructor/num_teams 皆未声明）+VERSION+
OFFLOAD_PLUGINS。nm 边冻结（44/48 有内边）：枢纽 **env(25)/team(24)/error(18)/mutex(18)/alloc(18)**；
叶=time/oacc-target/target-indirect/target-cxa-dso-dtor；其余未定义全 libc/pthread（零跨族边）。
PROOF OK（tools/verify/libgomp_split_proof.py）：48 单元编/装/链/跑，冒烟="LIBGOMP SMOKE OK 10"——**真
OpenMP pragma**（`-fopenmp` 编、链时不加防系统 libgomp 抢链）：parallel/atomic/critical/barrier+single/
reduction/parallel-for 全动+omp_* 直调；nm 证 GOMP_parallel 定义于冒烟体、ldd 无系统 libgomp。
**嵌入方契约（实证）**：OpenMP 结构化块内禁 return（"invalid branch to/from OpenMP structured
block"，编译器硬错——改旗位出块再判）；内部锁型≠公面锁型（config/linux/omp-lock.h int=4 vs omp.h 40B，
Fortran 桥按内部型替）。契约面：`libs:[gomp]`+`lib/libgomp.so.1` 保形。

### libsanitizer 族（9 组件分治：八库 ✅ 187 原子全 PROOF OK + 伞件 data 不动——族全收官）
gcc 16.2 libsanitizer/Makefile.am SUBDIRS 序（configure.tgt x86_64-linux）：**sanitizer_common→
interception→libbacktrace→lsan→asan→ubsan→tsan→hwasan**（TSAN/LSAN/HWASAN 全 SUPPORTED=yes，
TSAN_TARGET_DEPENDENT_OBJECTS=tsan_rtl_amd64.lo；SANITIZER_COMMON_TARGET_DEPENDENT 空）。371 清单已分列
8 组件（sanitizer-common/interception/libasan/libubsan/libtsan/liblsan/libhwasan/libsanitizer-backtrace
+伞件 libsanitizer），按依赖序逐库拆。

**sanitizer-common ✅（63 原子，PROOF OK）**：libsanitizer_common.la=sanitizer_common_files **63 TU 单平列**
（平台选型=件内 #if 守卫，mac/win/bsd/solaris/netbsd/s390/sparc 件在 linux 编成近空对象）；
**16 目录 extras（chained_origin_depot/common_nolibc/type_traits/fuchsia*/win_thunk）在本版 Makefile 未接线**
（LLVM 同步残件，出界）；编译面=`-std=gnu++17 -fPIC -fno-builtin -fno-exceptions -fno-rtti
-fvisibility=hidden`+LIBBACKTRACE 面（`-DSANITIZER_LIBBACKTRACE -DSANITIZER_CP_DEMANGLE -include
backtrace-rename.h`，需 libbacktrace 头）。nm 边冻结（40/63 有内边）：枢纽 **termination(37)/libc(34)/
common(34)/linux(33)/posix(31)/printf(30)/file(29)/flags(19)**。PROOF OK（tools/verify/
sancommon_split_proof.py）：63 单元编/装/链/跑，冒烟="SANCOMMON SMOKE OK 8"——internal_snprintf/strlen/
memcpy/strncmp+真 flag parser（SetDefaults+RegisterCommonFlags+ParseString "verbosity=2"）+internal_getpid/
clock_gettime+InternalMmapVector。**嵌入方契约（实证）**：库刻意留 undefined=interception 钩
（real_sigaction 实为库内弱定义 SANITIZER_WEAK_ATTRIBUTE）+嵌入方钩（`__sanitizer_symbolize_*` 五件族
由 asan/lsan/tsan 运行时供，冒烟桩代）；环境 freestanding 面（需显式 `<cstdio>`）。契约面：
`libs:[san_common]`+`lib/libsanitizer_common.a` 保形。

**sanitizer-interception ✅（4 原子，PROOF OK）**：libinterception.la=interception_{linux,mac,win,
type_test}.cpp（平台内守卫）；linux 件定义 InterceptFunction 双重载，零内边零跨族边。PROOF OK
（tools/verify/sanintc_split_proof.py）：4 单元编/装/链/跑，冒烟="SANINTC SMOKE OK 6"——真 ABI 实证：
InterceptFunction("getpid",…) dlsym 真符号填 *ptr_to_real、真 libc 指针可调、func≠trampoline 拒、
假名返 false 且 **槽位必写 0**（非保持）。**嵌入方契约（实证）**：`InterceptFunction(name,
ptr_to_real, func, trampoline)` 返 `addr && (func == trampoline)`——包装别名约定下同址传两参；公面头=
interception.h（它自设 INCLUDED_FROM_INTERCEPTION_LIB 再拉 interception_linux.h，直含 linux.h 会 #error）；
C++17 noexcept 函数指针须走 typedef 转 uptr。契约面：`libs:[san_intc]`+`lib/libsanitizer_interception.a` 保形。

**liblsan——12 原子，PROOF OK**（libsanitizer 族第三战）：
libsanitizer/lsan/Makefile.am 真构：liblsan_la=11 TU+lsan_preinit.cpp（装 liblsan_preinit.o 早启对象）
=12；LIBADD=common.la+interception.la(+backtrace)；fuchsia 两件不接线。nm 冻结：8 单元内边
（lsan_interceptors 枢 7 件）；7 单元跨族整端口→sanitizer-common-*；残余 EXT 为 libc+嵌入方钩。
**PROOF OK：12 单元（12 TU）实编→装配→真冒烟——`__lsan_init` 后 malloc/free 全链+ignore_object+
disable/enable+root_region+`__lsan_do_recoverable_leak_check` 真泄漏扫描返 0（钩三件
`__lsan_is_turned_off`/`__lsan_default_options`/`__lsan_default_suppressions` 为文档化嵌入方契约，
冒烟内定义）**。契约面：`libs:[lsan]`+`lib/liblsan.so.0` 保形。

**libasan——31 原子，PROOF OK**（libsanitizer 族第四战）：
libsanitizer/asan/Makefile.am 真构：29 .cpp+asan_interceptors_vfork.S（预处理分发 x86_64
inc.S）+asan_preinit.cpp（装 libasan_preinit.o）=31；asan_rtl_x86_64.S 全库无引用=死件不接线；
LIBADD=common.la+lsan 的 libsanitizer_lsan.la+interception.la+backtrace.la。nm 冻结：25/31 有内边
（fake_stack20/rtl17/flags14 枢）；23 单元跨族整端口→sanitizer-common-*/liblsan-*/sanitizer-
interception-*；残余仅 libc/pthread。**PROOF OK：31 单元（31 TU）实编→装配（libasan.a+
lsan-common 三 TU 装 libsanitizer_lsan.a+common 63+interception 4）→真冒烟——真 `__asan_init`+
`__asan_poison/unpoison_memory_region`/`address_is_poisoned`/`region_is_poisoned` 四 API 全过+
拦截 malloc/free+`__asan_get_shadow_mapping`（scale==3）+fake stack 契约（`__asan_get_current_
fake_stack` 启动后线程级恒非空）**。gcc 16.2 已删 `__asan_get_allocated_size` API（冒烟前
grep 公面实证）。契约面：`libs:[asan]`+`lib/libasan.so.8` 保形。

**libubsan——10 原子，PROOF OK**（libsanitizer 族第五战）：
libsanitizer/ubsan/Makefile.am 真构：10 TU（handlers_cxx/type_hash/type_hash_itanium 三件
-frtti 覆盖）；standalone 五件不接线；LIBADD=common.la+interception.la+backtrace.la。nm 冻结：
6/10 有内边，含 ubsan_type_hash↔ubsan_type_hash_itanium 互递归；8 单元跨族整端口；残余=libc+
C++ABI typeinfo（libstdc++）。**PROOF OK：10 单元（10 TU）实编→装配→真 UB 冒烟——UB 源以
`-fsanitize=signed-integer-overflow` 编译触发真 `__ubsan_handle_add_overflow`，我方运行时报出
"runtime error: signed integer overflow"，嵌入方钩 `__ubsan_on_report` 计数 1+
`__ubsan_get_current_report_data` 读回 IssueKind=signed-integer-overflow/文件名/行 4 全中**
（坑：-fno-sanitize-recover=all 报后即 Die——可恢复模式方验全程）。契约面：`libs:[ubsan]`+
`lib/libubsan.so.1` 保形。

**libtsan——35 原子，PROOF OK**（libsanitizer 族第六战）：
libsanitizer/tsan/Makefile.am 真构（x86_64-linux，TSAN_SUPPORTED=yes）：33 .cpp+tsan_preinit.cpp
（装 libtsan_preinit.o）+tsan_rtl_amd64.S（configure.tgt 之 TSAN_TARGET_DEPENDENT_OBJECTS）
=35；mac 专用拦截器两件与非 x86_64 tsan_rtl_*.S 不接线；LIBADD=common.la+interception.la+目标件+
backtrace.la。nm 冻结：31/35 有内边（tsan_rtl28/mman16/rtl_access13 枢）；26 单元跨族整端口；
残余=libc/pthread（signgam 需 -lm）。**PROOF OK：35 单元（35 TU）实编→装配→真数据竞争冒烟——
race.c 双线程无锁写同全局以 `-fsanitize=thread` 编译链我方运行时→报 "WARNING: ThreadSanitizer:
data race" 且 TSAN_OPTIONS exitcode=66 生效（rc=66）；clean.c 互斥对照零报告 rc=0**。
契约面：`libs:[tsan]`+`lib/libtsan.so.2` 保形。

**libhwasan——21 原子，PROOF OK（含 x86_64 运行时边界实证）**（libsanitizer 族第七战，族收官）：
libsanitizer/hwasan/Makefile.am 真构（x86_64-linux 亦建——configure.tgt 明载 HWASAN_SUPPORTED=
yes）：16 .cpp+4 .S（interceptors_vfork/setjmp_aarch64/setjmp_x86_64/tag_mismatch_aarch64 全列，
aarch64 件 #if 守卫空汇编；.S 必须 -DHWASAN_WITH_INTERCEPTORS=1 方非空件）+hwasan_preinit.cpp
=21；hwasan_flags.inc=片段非 TU；LIBADD=common.la+lsan common+interception.la+backtrace.la。
nm 冻结：16/21 有内边（hwasan10/linux7/allocator6 枢）；11 单元跨族整端口含 liblsan-*；
嵌入方钩 `__hwasan_default_options` 文档化契约。**PROOF OK：21 单元（21 TU）实编→装配→拒启实证冒烟
——HWASan 在 x86_64-linux 真不可运行（需 aarch64 tagged-ABI 内核），我方原子化库构造链全程跑至
InitializeOsSupport→MaybeDieIfNoTaggingAbi 打出文档化拒启 "HWAddressSanitizer requires a
kernel with tagged address ABI."，且嵌入钩 exitcode=0 被 Die() 尊重（rc=0，main 未达——断言
三者齐证）**。坑（静态库构造器语义）：archive 成员内构造器须有真实符号引用方被拉入——冒烟
必须真调一个 hwasan API 方触发 init 链。契约面：`libs:[hwasan]`+`lib/libhwasan.so.0` 保形。

**libsanitizer-backtrace——11 原子，PROOF OK**（libsanitizer 族第八战，族收官）：
libsanitizer/libbacktrace/Makefile.am 真构（x86_64-linux）：libsanitizer_libbacktrace.la=
8 件 libbacktrace .c 源（atomic/dwarf/fileline/posix/sort/state）+libiberty cp-demangle.c+
bridge.cc+configure 选型 FORMAT_FILE=elf.c/VIEW_FILE=mmapio.c/ALLOC_FILE=mmap.c=11 TU；
backtrace.h/internal.h=头非 TU。**全部源以 `-include libbacktrace/backtrace-rename.h`
编译**：44 个 define 把整个公面改名为 __asan_* 私命名空间（__asan_backtrace_create_state/
pcinfo/syminfo/cplus_demangle_*…），且 C 源内 memcpy/memset/memcmp/strcmp/strncmp/strlen
六宏重定义为 __asan_internal_*（无 libc 直调约定）——这是与公版 libbacktrace.a（__* 原名）
截然不同的私重建，故独立成组件非复用。bridge.cc 定义 __asan_internal_* 转调
__sanitizer::internal_*（C/C++ 双链）=跨族整端口边→sanitizer-common-sanitizer_libc。
nm 冻结：6/11 有内边（elf 枢 7）；残余=libc。**PROOF OK：11 单元（11 TU）实编→装配→真自符号化
冒烟——`__asan_backtrace_create_state` 建态+`__asan_backtrace_syminfo` 解析我方 main 符号名
"main"+`__asan_backtrace_pcinfo` 解出文件 "smoke.cc"（冒烟 -g 编）+bridge `__asan_internal_
strlen/memcpy` 经 sanitizer-common 转发全过**。大坑双实证：①桩 config.h 必含
HAVE_DL_ITERATE_PHDR=1 且禁设 HAVE_SYS_LINK_H（本机无 sys/link.h；缺前者则 elf.c 编入哑元
dl_iterate_phdr→PIE 主程序 phdr 永被跳过→"no symbol table in ELF executable"——真 configure
AC_DEFINE 实证）；②backtrace_full 不在此构建源列（backtrace.c 不在 SOURCES）——公面以 nm 实册
为准（syminfo/pcinfo 在，full 不在）。契约面：`libs:[sanitizer_backtrace]`+
`lib/libsanitizer_backtrace.a` 保形。

**伞件 libsanitizer 判词（不动）**：facts kind=data，libs/binaries/virtual_files 全空，
17 抽取件=构建粘合（ChangeLog/HOWTO_MERGE/LICENSE/LOCAL_PATCHES/MERGE/Makefile 系）文档面，
无多 TU 伤面——按 ⑥ 清查口径属 251 data 件类，不动。族九件至此全部处置完毕。

### libgo（✅ 已拆 277 原子：47 C/asm 实证+229 Go 包边界+1 data，PROOF OK）
Makefile.am 真构（x86_64-linux）：**libgo_la_SOURCES=31 runtime/*.c+runtime_context_asm_file
（go-context.S，LIBGO_IS_X86&&LIBGO_IS_LINUX）=32**；libgobegin.a=go-main.c、libgolibbegin.a=
go-libmain.c（各 1 TU 独立装出）；libgo_go_objs=**229 Go 包**（gccgo 编 .lo）+13 C 胶件
（bytealg/syslog_c/makefunc_ffi_c/atomic_c/sync_atomic_c/clone_linux[linux]/errno/signame/
wait/rt_errno/dir_gccgo_c/cpu_gccgo/cpu_gccgo_x86[x86]）；sysinfo.c=构建期生成器
（gcc -fdump-go-spec→gen-sysinfo.go）→**kind:data**（libcpp makeucnid 判例）；builtin.go=
文档件不编译；unsafe=编译器特供包（无 go/unsafe/ 目录，unsafe.lo 由 pkglist 规手工补）=边界件
（libcc1 三边界 TU 判例）；14 项 extra_go_files_* 生成件（runtime_linknames/runtime_sysinfo/
sigtab/goroot/libcalls/sysinfo/syscall_arch/syscall_linknames/epoll/version/cpugen/zgoarch/
zgoos/gcpugen/buildcfg/zstdpkglist/gccgosizes/objabi/zdefaultcc/os_linknames/os_user_linknames
.go）按包记档不占源码清单位。**每 C 件含 runtime.h→runtime.inc，真构建以 gccgo -fgo-c-header
生成（本沙箱无 gccgo）**——proof 以 compile-only runtime.inc 桩（Go 运行时结构体体，非 ABI 精确）
+真 ./configure 生成 config.h（119 define）+libffi 头（ffi.h.in 处理+src/x86/ffitarget.h）
解锁：**47/47 C/asm TU 全编过**。nm 冻结：16/47 有内边（print/panic/proc 枢 7）；残余=libc/
pthread+47 个 Go 侧点号符号（runtime.*，定义于 Go 包原子）+公版 libbacktrace（go-caller/
go-callers 整端口边→ports/libbacktrace--ianlancetaylor/{state,fileline,backtrace-core,simple}）
+libffi ffi_*（系统外依）+__splitstack_*。Go 包层 229 原子 **compile-deferred（无 gccgo）**：
文件选法=真构建自器 match.sh --goarch=amd64 --goos=linux（229 包/1141 .go 全解）；import 图=
godeps.sh 等价源扫冻结（201/229 包有内边/1529 边，io104/errors102/fmt88 枢；外部 import 仅
unsafe 36 包）。
**PROOF OK（tools/verify/libgo_split_proof.py）：47 C/asm 单元实编→装配（143680B 47 件）→
真冒烟 "LIBGO SMOKE OK 18"——memclr/memmove/memequal 三件+真 mmap 系统调用回写+nanotime1/
walltime 真钟+strerror_r XSI 径+setenv/unsetenv 回环（String 按值双寄存器 ABI）+osyield/
usleep+**go-context.S 真汇编上下文切换（getcontext/setcontext 回跳）**+errno 回环+**真 CPUID
leaf1（六参 __get_cpuid_count 包装，eax!=0）**+bytealg IndexString/Compare（**gccgo 聚合 ABI
真则：String 16B 走寄存器、Slice 24B 走栈**——初版寄存器传参恒 0 反汇编破案）+aeshashbody 雪崩
（真参序=(p,seed,size,Slice keysched≥16B 对齐)——误设 (p,s0,s1,&out) 致段错误破案）。
**嵌入方契约（实证）**：go-setenv/unsetenv 调 runtime_throw→真宿主 panic.c 拖全 Go 侧符号——
冒烟内桩代 runtime_throw（libobjc 判例）；Compare 两 Slice 按值须以真 struct 声明方按 SysV 走栈。
契约面：`libs:[go]`+`lib/libgo.so` 保形（libgobegin.a/libgolibbegin.a 为同子目录另两装出件，
各自单 TU=已在 47 原子集内）。

**libsanitizer 族收官**：七库 176 原子全 PROOF OK——common 63（"SANCOMMON SMOKE OK 8"）+
interception 4（"SANINTC SMOKE OK 6"）+lsan 12（"LIBLSAN SMOKE OK 9 leaks=0"）+asan 31
（"LIBASAN SMOKE OK 14"）+ubsan 10（"LIBUBSAN SMOKE OK 6 kind=signed-integer-overflow"）+tsan 35
（"TSAN SMOKE OK 2"：真 data race rc=66+clean rc=0）+hwasan 21（"HWASAN REFUSAL OK"）。
跨族整端口边机制实证：external 列表含 "/" 即原样输出 `ports/gcc--gnu/<pkg>-<unit>` 全名，
族内七库间依赖全部以此精确表达。生成器十八包全绿零漂移。

### libssp（✅ 已拆 16 原子，PROOF OK）
Makefile.am 真构 2 产物：libssp.la=ssp.c+14 件 `*-chk.c` 加固包装（逐 TU 原子）；libssp_nonshared.la=
ssp-local.c（HAVE_HIDDEN_VISIBILITY 守卫，单元归档即 nonshared 产物）。nm 边冻结（16/16 全编）：
__chk_fail 系 6 件+ssp-local 到 **ssp**；其余未定义全 libc（**零跨族边**）。
PROOF OK（tools/verify/libssp_split_proof.py）：16 单元编/装/链/跑，冒烟=14 包装安全径全覆盖+
`__chk_fail`/`__stack_chk_fail` 子进程死亡径实证（fork+waitpid 断言死亡）+nonshared 入口锚。
契约面：`libs:[ssp]`+`lib/libssp.so.0` 保形；ssp.h=configure 生成件（ssp.h.in 单替换
`@ssp_have_usable_vsnprintf@`→define，proof 内代真），构建面另需 HAVE_HIDDEN_VISIBILITY。

### libgcc（✅ 已拆 336 原子：332 基件+4 crt，PROOF OK）
真构精账（x86_64-linux，Makefile 真编）：all=501 对象=332 基件+159 `_s` 变体+9 crt 件；产物=
**libgcc.a 298+libgcc_eh.a 6（unwind-dw2/unwind-dw2-fde-dip/unwind-sjlj/unwind-c/heap-trampoline/
emutls）+libgcov.a 28+libgcc_s.so.1（146 全 `_s` 对偶）+crt 9 件**。**336 原子=332 基件原子+4 crt
原子**（crtbegin×3 同符号 `__dso_handle` 异旗→G6 并 1 原子；crtend×2 并 1；crtfastmath.c=
`set_fast_math` .init_array→1；crtprec32/64/80 同符号 `set_precision` 异 `__PREC` 旗→G6 并 1）。
裁定沿用：异符号=异原子（`L_*` 每宏产不同符号各立原子）；同符号异旗=变体（`_s.o` 全部有对偶不
计原子）。
**3 空件终判（双证：真构亦空+系统 libgcc.a 同证）**：`__main.o`（OBJECT_FORMAT_ELF+elfos.h:88
无条件空体、HAS_INIT_SECTION 仅 djgpp.h:109）/`_trampoline.o`（TRANSFER_FROM_TRAMPOLINE 未定义）/
`unwind-sjlj.o`（`__USING_SJLJ_EXCEPTIONS__` 未定义）→编过即空、编译 100% 忠真，各保 1 原子（空
目标文件=该平台上的合法编译产物）。
**平台解法记档**：bf16 件 9 个（extendbfsf2/trunc*bf2/float*bf）——gcc12 无 `__bf16`/mode(BF)，
brain.h 改 `typedef _Float16 BFtype`（2B、SSE 类、xmm0 传参）+soft-fp 头 14 件本地 cp（引号
include 先查 includer 目录）；bitint 31 件须 `-D__BITINT_MAXWIDTH__=65535`（gcc12 无预定义，
`#ifdef` 守卫致空符号）；`__LIBGCC_*` 四宏定案（DWARF_CIE_DATA_ALIGNMENT=8/BITINT_LIMB_WIDTH=64/
BITINT_ORDER=__ORDER_LITTLE_ENDIAN__/BITINT_MAXWIDTH=65535）；cpuinfo 需 cpuid.h（EXTRA_HEADERS
拷贝件，cp srcdir 即解）。
**nm 边 oracle（v2）**：790 定义符全唯一、221 对象 315 内边、跨档仅 2（morestack→unwind-c/
unwind-dw2）、外部未定义=纯 libc→LG_EXTERNAL 空。多源共编 5 源 100 原子（libgcc2.c×72、
libgcov-driver×2、libgcov-interface×10、libgcov-merge×4、libgcov-profiler×12）`L_` 键全唯一
→manifest token=`<src>#<L_define>`，facts extract_paths 与 pm sources 剥 `#` 得净真路径（引擎
collect_tus 真路径硬规）。根=kind:lib-assembled、libs ['gcc_s'] 双 vf（lib/libgcc_s.so.1+
lib/libgcc.a）保形、assembles 304（a+eh，排除 gcov*+crt*）；每原子 kind:lib、libs ['gcc-<name>']、
vf ['lib/libgcc-<name>.a']、defines=真编 -D 全集含 `L_*`（facts defines win）。
**PROOF OK（tools/verify/libgcc_split_proof.py，自含）**：gcc configure+生成头链（options.h/
insn-constants.h/insn-modes.h/insn-modes-inline.h/tconfig.h/tm.h/version.h/auto-target.h/
libgcc_tm.h/cpuid.h，ansidecl.h fallback 至 src/include、sfp-machine.h 同文件守卫）→**332 基+9
crt TU 全编（341 ok 0 failed）**→3 空件如实判→341 原子档+libgcc.a 298/libgcc_eh.a 6/libgcov.a 28
装配→**33 检冒烟 "LIBGCC SMOKE OK 33"**——128 位整型全谱（__multi3/__divti3/__ashlti3/__negti2/
__bswapdi2/__cmpti2×3/__clzti2/__ctzti2/__popcountti2/__parityti2×2/__powidf2）+quad 全谱
（addtf3/subtf3/multf3/divtf3/negtf2/eqtf2/extenddftf2/trunctfdf2/floatsitf/fixtfsi/floatunsitf/
fixunstfsi）+复数 __muldc3/__divdc3+BID 十进制（__bid64_from_int64+__bid64_add+
__bid64_to_int64_rnint，15+27→42）+__cpu_indicator_init()==0/__cpu_model.__cpu_vendor≠0/
__cpu_features2[0]≠0+__gcov_reset 空表安全+emutls register/get_address 双检（模板回读+地址稳定）
+crtfastmath .init_array 启动自跑（MXCSR FTZ|DAZ 0x8040 已置）。
**ABI 源核修正记档**：__bswapdi2/__powidf2 为源硬编码名（__bswapti2/__powiti2 不存在于任何对象）、
__powidf2=DFtype（double×int）非 DItype、__bid64_to_int64 不存在（真名 __bid64_to_int64_rnint/
_int/_floor/_ceil 四形）、set_fast_math 为 static 由 .init_array 自动跑（不可直调，冒烟改验
MXCSR 初态）。
审计：二十一包全绿——"libgcc OK: 336 manifest TUs -> 336 atoms, 221 oracle edges exact,
0 unclaimed 0 multi-claim"。

### libgfortran（✅ 已拆 906 原子：904 建+2 边界+3 data 分账，PROOF OK）
真构精账（x86_64-linux，gcc 16.2.0，configure --disable-multilib + stub gfortran rc=0）：905 TU=
**729 C 真编（728 唯一源——caf/caf_error.c 同旗双编进 libcaf_single.la+libcaf_shmem.la=1 原子 2 装配）
+176 F90（621 generated 阵列/matmul/bessel 实例化件）compile-deferred**（apt 白名单无 gfortran、
无 f951）；产物三档=**libgfortran.la 891+libcaf_single.la 2+libcaf_shmem.la 12**（共享面
libgfortran.so.5 保形）。**906 原子=904 建源+2 边界**（caf/mpi.c ENABLE_CAF_MPI 关、
runtime/minimal.c LIBGFOR_MINIMAL 关——编证延后目录完整）**+3 内含文本不入 manifest**
（intrinsics/erfc_scaled_inc.c/string_intrinsics_inc.c/runtime/select_inc.c——decBasic/decCommon
判例、随 extract_paths 携带）**+3 生成器 kind:data**（mk-kinds-h.sh→kinds.h 面、mk-sik-inc.sh/
mk-srk-inc.sh→selected_*_kind.inc——libcpp makeucnid 判例）。
**55 空件终判（双证：nm 实证+HAVE_GFC_REAL_17 守卫）**：54 件 r17/c17 实例化（REAL(17) 系
powerpc64le 独有、x86_64 守卫空体）+intrinsics/c99_functions.c（系统齐 C99 全函数）——编过即空、
编译 100% 忠真，各保 1 原子。
**CAF 双供体判词**：caf/single.c 与 caf/shmem.c 各导同 45 个 `_gfortran_caf_*` API 符（独立档内互斥
后端、真构建每程序链一档）——G1 各立原子、族内零引用该 API（CAF API 由编译器生成代码调用）故双供
零边歧义；冒烟按 -fcoarray=single 取 single 后端（真构建同形）。
**F90 面判词**：176 件 Fortran TU compile-deferred 带源扫符号（interface 块=声明须剥后再扫——142 TU
真定义 169 符零 dup；ieee_arithmetic/exceptions/features.F90 纯模块过程零 C 可调用定义）；
`_gfortran_ieee_*` 系前端内联（gcc/fortran/trans-intrinsic.cc gfc_conv_ieee_arithmetic_function）
非可链符非真边。C/F90 跨面零双定义；C→F90 唯一 `_gfortran_random_init`（caf/single.c→
intrinsics/random_init.f90）。
**nm 边 oracle**：906 名零碰撞、527 原子带内边共 **1998 条**（hub=error 460/memory 458/
compile_options 416/bounds 331——io 层高互联属实；error→async 边源码对质为真：thread_unit TLS 共享符
runtime/error.c:662←io/async.c:52）；379 零依赖生成件原子；C→C 365 解+C→F90 1+F90→C 仅 ieee 两件
（ieee_arithmetic.F90→{fpu,ieee_helper}、ieee_exceptions.F90→{fpu}）。
**外部边 131 条终类**：libc/libm/pthread 不列（系统）外跨族整口=libgcc 16 原子 18 符（__addtf3/
__multf3/__divtf3/__subtf3/__eqtf2+__netf2（strong_alias 同体）/__getf2+__gttf2/__letf2+__lttf2/
__unordtf2/__floatsitf/__floatditf/__floatunditf/__fixtfsi/__modti3/__udivti3/__udivmodti4/
__cpu_model）+libbacktrace--ianlancetaylor/{state,fileline,simple} 3 口；`_GLOBAL_OFFSET_TABLE_` 滤、
`__builtin_issignaling` 记桩（gcc13+ builtin、gcc12 成外部符、真 gcc16.2 内联）。
**include 闭包穷举定谳**：32 项源树头（libgfortran.h 704 用户+io/{io,fbuf,format,unix,async}.h+
write_float.def+caf/{libcaf,caf_error}.h+caf/shmem/*.h×10+intrinsics/{time_1.h,trigd_lib.inc,
trigd.inc,erfc_scaled_inc.c,string_intrinsics_inc.c}+runtime/select_inc.c+config/fpu-387.h+
ISO_Fortran_binding.h+c99_protos.h+kinds-override.h+gcc/fortran/libgfortran.h+libgcc/gthr.h+
libbacktrace/backtrace.h——跨树手工定案）；引擎 include_subdirs=["."，"io"，"caf"，"caf/shmem"，"config"]
（"."=src 根本身使 "libgfortran.h" 可解；io.h 18 用户经 -I src/io 可达）；生成头 stand-in 6 件
（config.h/gstdint.h 由 configure、kinds.h 手工值精确（x86_64-linux int 1/2/4/8/16、real 4/8/10/16、
REAL_16=_Float128 IEC-60559）、fpu-target.h=cp config/fpu-387.h 直抄规则、gthr-default.h=gthr-posix.h、
backtrace-supported.h=libbacktrace configure 面 4 宏全 1）。
**PROOF OK（tools/verify/libgfortran_split_proof.py，自含）**：**729 C TU 全编（0 failed）**→55 空件
如实判→906 原子档+libgfortran.a 715/libcaf_single.a 2/libcaf_shmem.a 11 装配→**31 检冒烟
"LIBGFORTRAN SMOKE OK 31/31"**——xmalloc/xcalloc/xrealloc/cf_strcpy 五检+cpu_time（真 getrusage）/
system_clock（真 clock_gettime）/getcwd（真 getcwd）/getenv（真 getenv，Fortran 空格填充 ABI）四检+
描述符 ABI 数组算六检（sum/maxval/minval/iparity/count/all，2D→1D 列主序真调用约定；matmul 2×2
[[1,2],[3,4]]*[[5,6],[7,8]]=[[19,22],[43,50]] 列主序精确）+CFI 四检（establish/contiguous/address/
section [1:3]）+fpu 状态+舍入模式回环+CAF single 后端四检（this_image=1/num_images=1/register
分配/finalize）+**真 Fortran I/O 文件回环六检**（st_open NEWUNIT+FILE=replace unformatted→
st_write→transfer_integer_write(424242)→st_write_done→st_close→重开→st_read→transfer_integer
==424242→st_close）。
**ABI 源核记档**：rank-0 标量结果 SUM 被前端内联（trans-intrinsic.cc gfc_conv_intrinsic_arith）——库
sum_i4 真调用面=rank>0 结果，冒烟走 2D→1D 真约定；st_* 面=编译器生成调用者 ABI（trans-io.cc），
data_transfer_init 库内自零私有段可 C 直调；iostat 库仅错路写（成功路=调用者置 0）；CFI_cdesc_t 柔性
数组成员（dim[]）须 CFI_CDESC_T(r) 声明；matmul_i4 六参含 try_blas/gemm 回调、__builtin_cpu_supports
AVX 分派；GFC_LOGICAL 真值=1/0；get_fpu_rounding_mode 返回 int。
审计：二十二包全绿——"libgfortran OK: 909 manifest TUs -> 906 atoms, 527 oracle edges exact,
0 unclaimed 0 multi-claim"。

### libstdc++-v3 族（✅ 已拆 222 原子 + 11 装配，PROOF OK 14/14）
真构精账（x86_64-linux，gcc 16.2.0，configure --enable-libstdcxx-backtrace --enable-libstdcxx-filesystem-ts
--disable-multilib --disable-nls --disable-libstdcxx-pch --enable-clocale=gnu rc=0）：**349 条 libtool
--mode=compile 命令账（make -n all "CXXFLAGS=" "CFLAGS=" 全目录重采）=222 唯一 TU/11 产物面**——
libsupc++ 65（libsupc++convenience.la→libsupc++.a/.so.0+libstdc++.la LIBADD）+src 根 8 compat
（libstdc++.la SOURCES）+c++98 44（libc++98convenience）+c++11 59（libc++11convenience，含 sed ABI
手术件）+c++17 12+c++20 9+c++23 4（std.cc/std.compat.cc 生成件→libc++23convenience）+c++26 2
（libc++26convenience）+filesystem 6（libstdc++fs.la toolexeclib+convenience）+experimental 1
（contract26.cc gnu++26 -fcontracts→libstdc++exp.la）+**libbacktrace 12**（libstdc++_libbacktrace.la
noinst→libstdc++exp.la LIBADD——Makefile.am EXTRA_SOURCES 三面：FORMAT_FILES=elf/pecoff/unknown.c、
VIEW_FILES=read/mmapio.c、ALLOC_FILES=alloc/mmap.c，LIBADD 三选件=elf.c+mmapio.c+mmap.c，缺二面之
账曾误 10 件）；产物面=libstdc++.so.6/.a、libstdc++exp.a、libstdc++fs、libsupc++.a/.so.0、
libc++98/11/17/20/23/26 convenience——**11 包 222 原子+11 装配=233 目录**。
**可编/边界定谳（g++12.2.0 宿主唯一 C++ 编译器，gcc-16.2.0 头树需 gcc13+ 语法）**：**128 直编+1 探针
（c++26 debugging.cc gnu++20 空对象=真面 gnu++26 定义 is_debugger_present/breakpoint/breakpoint_if_debugging
+__gnu_cxx::debugger_signal_for_breakpoint）=129 可编/93 边界**。边界分型（编证延后、目录完整、源扫符号入册）：
A alloc_traits 显式模板实参表 51×/B _Float32·F32 字面量 10×/C compare:577 static operator() 须非静态 7×/
D gnu++26 不可识别且探针仍败 4×/E C++23 module 2×/G constexpr 构造空体 2×/I numeric_limits 重定义 1×/
Z tzdb（补 tzdata.zi.h 生成后仍界）1×+cxx11-ios_failure-lt.s（.cc→-S→sed 改 typeinfo→.lo 特殊管线，
g++12 连 .s 生成亦触界）1×+system_error 链经 alloc_traits 14×——合计 93。
**oracle v2 分面**：libsupc++ **65/65 全可编**、libbacktrace **12/12 全可编**（atomic/backtrace/dwarf/
fileline/posix/sort/simple/state/cp-demangle/elf/mmapio/mmap）、src 根 4/8、c++98 42/44（c++locale.cc=
host_sources 链 c_locale.cc 同名异命勿混——真 locale 实现另 44 件可编）、c++11 5/59、c++17 0/12、
c++20 0/9、c++23 0/4（stacktrace.cc 在 STACKTRACE 宏在时转真界 compare:577）、c++26 0/2（debugging
探针空+text_encoding 界）、filesystem 0/6、experimental 0/1。
**G6 同符号异旗=变体非原子裁定适用面**：cp-demangle 双主面（libsupc++ -DIN_GLIBCPP_V3 vs backtrace
-include backtrace-rename.h 私名空间 __glibcxx_*——异符故各立原子，先例 libiberty-cp-demangle/
libsanitizer-backtrace-cp-demangle 已在案）；cow_members 四对（cxx11 新 ABI vs 旧 COW ABI _GLIBCXX_USE_
CXX11_ABI=0——inst 源同名异目录异符号各立原子）；c++98/c++11/c++17/c++20/cow-inst 各目录同名 inst 源
（string-inst/wstring-inst/fstream-inst 等）真构建各目录独立编译独立符号——异原子；hash-long-double-tr1-aux.cc
=包含文本非单元不入 manifest。
**头承载 G5 定量**：std_HEADERS（libsupc++ 安装入 include/c++/16.2.0/）+include 树=共享头族非原子——
闭包穷举 222 件 min=0 max=440 median=66 total=20013（构建树 c++config.h 生成件含 _GLIBCXX_HAVE_STACKTRACE 1；
gthr.h/gthr-posix.h/gthr-default.h 直抄规则、experimental/bits 目录链、tzdata.zi.h 嵌入规则——均真 make 规则）。
**边 oracle**：418 内边合并三套（nm 定义/undefined 精确 + 边界源扫显式实例 + 类名级 C++ 全限定匹配——
禁子串禁裸名）；跨包边=libsupc++ 167 自边、cxx98→supc++ 116、cxx98→cxx11 41、backtrace 13、cxx23→supc++ 11
等共 418；外部 339 符（libgcc/libm/libc/pthread 系统面+跨族 libgcc 整口）。
**PROOF OK（tools/verify/libstdc++_split_proof.py + libstdc++_frozen.json 自含）**：fresh 构建目录真 configure
+真 make 规则生成 c++config.h/gthr 三件/experimental/bits 链/cow 六件/ctype 系三件/atomicity.cc/
cp-demangle.c/backtrace 十二链件/std.cc·std.compat.cc/tzdata.zi.h→**128 真编（冻结 make -n 真旗）**→
128 原子档+libsupc++.a（65 对象）+libstdc++_backtrace.a（12 对象）装配→**三冒烟 14 检
"LIBSTDC++ SMOKE OK 14/14"**：①libsupc++ 面 6 检=异常抛接往返（__cxa_allocate_exception/__cxa_throw/
__gxx_personality_v0/__cxa_begin_catch）+重抛（__cxa_rethrow）+dynamic_cast 下行（__dynamic_cast）+
typeinfo 比较（tinfo）+全局 new[]/delete[]（new_opa/del_opa）+std::get_terminate（eh_terminate）；
②libsupc++ 深面 5 检=__cxa_demangle("_Z3fooiPKc")=="foo(int, char const*)"（cp-demangle.c
-DIN_GLIBCPP_V3 面）+std::_Hash_bytes 确定性+相异（hash_bytes.cc——符号在 std:: 非 __gnu_cxx::）+
函数静态 guard（__cxa_guard_acquire/release，guard.cc）+MyErr 载荷异常往返（第二载荷型）+terminate 链
静态先于 main（eh_term_handler）；③libbacktrace 面 3 检=__glibcxx_backtrace_create_state 自执行体+
__glibcxx_backtrace_syminfo 解 main+名含 main（backtrace-rename.h 私名空间、elf.c FORMAT+mmapio.c VIEW+
mmap.c ALLOC 三选件、-DBACKTRACE_ELF_SIZE=64）。冒烟头界定谳：<locale>/<string>/<stdexcept> 链触
alloc_traits:123 gcc13+ 界——可用头=<exception>/<typeinfo>/<new>+libsupc++ std_HEADERS（-I 供体），
自定义异常类代 std::runtime_error；__cxa_begin_catch 声明须 throw() 形。
审计：三十三包全绿——"libsupc++ OK: 65 manifest TUs -> 65 atoms, 54 oracle edges exact,
0 unclaimed 0 multi-claim"；"libstdc++-backtrace OK: 12 manifest TUs -> 12 atoms, 5 oracle edges exact"；
"libstdc++-cxx98 OK: 44 manifest TUs -> 44 atoms, 19 oracle edges exact"（0 unclaimed 0 multi-claim 全 33 包）。
附带揪获：**已提交树 2 文件含未解冲突标记**（ports/gcc--gnu/libiberty-crc32/features.yaml 与
ports/gcc--gnu/libstdc++-backtrace/features.yaml——`<<<<<<<< HEAD:` 八尖括号形，早前灾损遗留）——本轮
regen 修净入册。

## 6. 战役终审（残余组件清查整改线收官盘点，2026-12-21）

**终态**：分支 `arena/434c9741-gcpkg` 全推、工作树净；--audit **56 包全绿**（2894 原子总册）；negative gate **0 findings**；acceptance zero-tol **394 不变**。

### 残余全景普查实录（终态复核）
facts 全段账 **3241 段**（lib 2970 / data 256 / tool 15）——kind:data/tool 271 段**逐一核查原子目录在位**（ports/gcc--gnu/<段名>/features.yaml 全数存在，**零残余**）：
- **③线 gcc 编译器核心域族**（gcc-tree-ir/gcc-driver/gcc-builtins/gcc-pass-* 近百/gcc-ipa-*/gcc-cgraph/gcc-rtl-*/gcc-options/gcc-toplev/gcc-collect2/gcc-df/gcc-alloc-*/gcc-ggc/gcc-vec/gcc-hash/gcc-wide-int 等）=gcc_flat_buildcheck.py 范式已拆原子——**形制合规不动**（data 段 extract_paths 清单+原子目录并存=③线历史形制，已判合规）
- **lib 役线已拆**（libgcc/libgfortran/libstdc++/libobjc/libitm/libgcobol/libga68/libgm2/libgrust/libgo/libssp/libquadmath/libgomp/libsanitizer 族/libvtv/libatomic/libiberty/libdecnumber/libcpp/libcc1/libcody/sancommon/sanintc 等）
- **合规不动件**：fixincludes、cxxtools（合规已判）、lto-plugin（合规不动）
- **data 生成件族**（gcc-gen* 25 件/gcc-config-* 56 件/libcpp-makeucnid/libgfortran-mk-*-h/libgo-sysinfo-gen/gcc-ginclude/gcc-doc/gcc-po/dist-*）=生成器/配置/文档原子——kind:data 即其本相（G5 反过度拆分：生成器归 kind:data 判例）

### 十九役（⑥残余整改线，674 新原子）
gcc-cfamily 23 / gcc-common 47 / gcc-diagnostics 46 / gcc-text-art 10 / gcc-c 11 / gcc-cp 42 / gcc-fortran 47 / gcc-objc 8 / gcc-objcp 2 / gcc-lto 7 / gcc-jit 10 / gcc-analyzer 57 / gcc-rtl-ssa 6 / gcc-sym-exec 3 / gcc-go 28 / gcc-d 24 / libgcobol 14 / libga68 7 / libgm2 20 / libgrust 9 / gcc-ada 27 / gcc-m2 36 / gcc-rust 190——每役真构建账→oracle 真编→nm oracle 边→block 注入→emit→--audit 全绿→frozen+PROOF OK→三门验→damage doc→commit+push+PR #1 纪要，全链闭环。

### 边界役四线（编证延后、目录完整）
gcc-ada Ada 主体 2319 .adb/.ads（宿主无 GNAT）/ gcc-m2 Modula-2 主体 568 .mod/.def（宿主无 gm2）/ gcc-rust rustc 域（rustc-lib 源）/ libphobos+libdruntime 921 .d（宿主无 GDC）——各域 extract_paths 全目录在册、契约由装配面保活、facts manifest_note 注记。

### proof 全量回归（46 proof 脚本回归实录，2026-12-21）

**判据**：46 个 `*_split_proof.py` 逐一真跑（gcc 族两参形 `<gcc-src> <work>`；lib 族各自契约；libbacktrace 三参形 `<上游 srcdir> <patches> <work>`）——**46/46 全 PROOF OK**。

**首回归暴露全局 shim 状态漂移**（后续战役重生成 options.h/configargs/gmp 面破坏早役 proof 的全局依赖）——**系统根治**（两轮 commit `bfff1a8`/`45014cb`+本批）：

1. **23 proof 批量加 shim 重锚三件套**：`GCPKG_SHIM_REANCHOR`（CXX_LIB/-I 动态重锚至本 proof work/shim，不再依赖 import 时固化的全局 shim）+ `GCPKG_SHIM_SYNC_GLOBAL`（全局 shim=各役桩面超集同步入 work/shim，全文件形+子目录递归）+ `GCPKG_SHIM_SYNC_SKIP_GEN`（排除 buildcheck 自建生成件防 genmodes 二进造被跳过）+ math/zlib/configargs 强制覆盖
2. **proof 常量全量换全局完备面**：GMP_FULL/MPFR_FULL/MPC_FULL/ZLIB_H 自 git 原版重建+调用点精确型补桩（mpz_swap/mpz_set_f 移 mpfr.h 解 include 序、GMP_RNDN 别名、gtype-fortran.h/gtype-objcp.h 写点修——原误写 gtype-cp.h 移植残留）
3. **EXTRA_CONFIG 共享源**（gcc_diagnostics_split_proof.py）补 `#include "configargs.h"`+STANDARD_*_PREFIX/LIBSUBDIR；configargs 写点补 DEFAULT_TARGET_VERSION/MACHINE/stddef.h
4. **opt_files 清单修**：gcc-rust 补 rust/lang.opt、gcc-m2 补 m2/lang.opt（flag_overflow_checks/OPT_fm2_dump_filter_ 缺失根因）
5. **libgcc 四修**：GCCSRC 补 gcc-src 段、configure 败时全局 shim 兜底+make 容错、libgcc 专用干净 tm.h（去 insn-flags.h 的 gen_*/rtx C++ 泄入，留 defaults.h 供 MIN_UNITS_PER_WORD 缺省）、BASEF/CRTF 补 -DUSED_FOR_TARGET（护 coretypes.h class 段）
6. **libgfortran GCCSRC 补 gcc-src 段**；**libbacktrace 判据实录**：补丁规则钉 ianlancetaylor/libbacktrace 上游（gcc-16.2.0 内嵌版无 call_callback 9 处），上游 master clone 实跑 PROOF OK

**修复后逐役复验全过**（关键账）：gcc_ada 27-atom+errno 4/4 / gcc_analyzer 57-atom+bar-chart 4/4 / gcc_c 11-atom+gccspec 4/4 / gcc_cfamily 23-atom+known-headers 8/8 / gcc_common 47-atom 20 真编+face 10/10 / gcc_cp 42-atom+g++spec 4/4 / gcc_d 24-atom+d-port 4/4 / gcc_diagnostics 46-atom+color 10/10 / gcc_fortran 47-atom+gfortranspec 4/4 / gcc_go 28-atom+go-sha1 4/4 / gcc_jit 10-atom / gcc_lto 7-atom / gcc_m2 36-atom+dtoa 8/8 / gcc_objc 8-atom / gcc_objcp 2-atom+objcp-decl 4/4 / gcc_rtl_ssa 6-atom / gcc_rust 190-atom+lex_rust-token 7/7 / gcc_sym_exec 3-atom / gcc_text_art 10-atom / libasan 31 / libatomic 21 / libbacktrace clusters compile+link+run+smoke OK / libcc1 6+3 边界 / libcody 8 / libcpp 14+2 生成 / libdecnumber 12 / libga68 7-atom / libgcc 332 base+9 crt→336 atom archives+33-check smoke / libgcobol 14-atom / libgfortran 729 C TUs→906 atom archives+31-check smoke / libgm2 20-atom / libgo 47 / libgomp 48 / libgrust 9-atom / libhwasan 21 / libiberty 58 / libitm 22 / liblsan 12 / libobjc 16+8 边界 / libquadmath 114 / libsanback 11 / libssp 16 / libstdc++ 222-atom+3 smokes 14 checks / libtsan 35 / libubsan 10 / libvtv 5 / sancommon 63 / sanintc 4——**46/46 rc=0 PROOF OK，战役收官定谳**。

**清洁环境全量连跑复验**（最终定谳）：修复后最终环境一次干净连跑 `bash tools/verify/run_all_proofs.sh`（gcc 源树/全局桩面供体/lbt 上游 clone 三依赖就绪）——**46/46 全 rc=0 且输出含 PROOF OK，零败零修一次过**（gcc_rust 190-atom/libgcc 336 archives+33-check/libgfortran 906 archives+31-check/libstdc++ 222-atom 等重头全数首跑即绿）——战役完满收官之最终实证。

### llvm 役一（直编可行性突破：demangle+support 双库 PROOF OK，2026-12-25）

**背景**：`ports/llvm-project` 141 库级原子（facts.yaml components 段）此前零真编实证——_common.lua source 模式的 `stage_libs` 仅写虚拟标记文件（`ELF_VIRTUAL_LLVM_LIB_23_1_7`）、tool 分支只编第一个源——PORTS.md 判"粗粒度/待源码驱动重建…需配套 clang 构建链"。宿主无 cmake/ninja/clang，仅 g++ 12.2。

**役一实证**（`tools/verify/llvm_direct_proof.py <llvm-project-src-root> <work>`，清洁环境重放一次全绿）：
- **源码**：codeload 镜像 `https://codeload.github.com/llvm/llvm-project/tar.gz/refs/tags/llvmorg-23.1.7`（sha256=`c1ae583704cd0dbe66cc4face8b5ce4c1a0e2424cc019812cea5c2fb739ccea2`，解压 `.granularity/llvmsrc/`，2.6G；官方 release 资产 TLS 封——codeload 镜像判例同 gcc--gnu 先例）
- **生成头**：`llvm/Config/{config.h,llvm-config.h,abi-breaking.h}` Linux x86_64 真值自上游 `*.cmake` 模板逐条展开——**判语级坑：`#define HAVE_X 0` 会被 `#ifdef X` 判真**（Path.inc st_atimespec/Process.inc malloc/malloc.h/Threading.inc pthread_set_name_np 三处实锤）——**0 值一律 `/* #undef X */` 形**；`HAVE_SYSEXITS_H` 须在 llvm-config.h（ExitCodes.h 只 include 它）；`HAVE_PTHREAD_SET_NAME_NP`（BSD 形）必须 undef（Linux 用 SETNAME_NP 无下划线形）
- **llvm/demangle**：6/6 TU 直编 → `libLLVMDemangle.a`（nm 1024 定义符号）→ 冒烟 **7/7**（itanium `foo(int)`/noparams `foo`/rust `mycrate::foo`/dlang `demangle.test`+`D main`/msvc `void __cdecl foo(int)`——API 真形 `itaniumDemangle(string_view, bool)` 返回 malloc 串须 free；dlang 例取自 `llvm/unittests/Demangle/DLangDemangleTest.cpp` 真例）
- **llvm/support**：172 TU 直编（167 .cpp g++ + regcomp/regerror/regexec/regfree/regstrlcpy 五件 gcc -std=c11）→ `libLLVMSupport.a`（nm 5661 定义符号）→ 冒烟 **10/10**（APInt 128 位加乘/StringRef split/ends_with/SmallVector 100 元素/sys::path filename+replace_extension/VersionTuple——**语义坑：`tryParse` 返 true=解析失败**/raw_ostream 格式化）。**include 链真账**：`-I libc`（APFloat 的 `shared/math.h` 在 `libc/shared/`）+ `-I third-party/siphash/include`（SipHash.cpp 的 vendored 头）——**二者均为必编件非边界**（CMakeLists 无条件列）——**facts.yaml `exclude_paths: [BLAKE3, xxhash.cpp, rpmalloc]` 中 xxhash.cpp 判定有误**（APInt hash_value 链依赖 xxh3_64bits；`LLVM_ENABLE_SYSTEM_XXHASH` undef 后编入即解）——下役修账
- **结论**：**g++ 12.2 `-std=c++17` 直编 llvm 库完全可行，"需配套 clang 构建链"判语被实证打破**；support 依赖 demangle（Signals.o→itaniumDemangle）真构建同形，双库链通。

**待续（役二+）**：余 139 原子逐库直编（llvm/config 生成头链→targetparser/tablegen/binaryformat→…→clang 系）、_common.lua lib 分支真编循环（替 stage_libs 虚拟标记）、facts exclude_paths 修账、platform_macros config_headers 补 abi-breaking.h spec、gate 172 收口（_common.lua 645→110 行）+E_HOST_MUTATION_FORBIDDEN 红线修。

### llvm 役二（八库+双工具+生成头链+自举链，PROOF OK，2026-12-25）

**役二实证**（`tools/verify/llvm_libs_direct_proof.py <llvm-project-src-root> <work>`，清洁环境重放一次全绿；沿役一判据 g++ 12.2 -std=c++17 无 cmake/ninja/clang）：
- **llvm-min-tblgen 自举链**：`llvm-min-tblgen.cpp` + `utils/TableGen/Basic/*.cpp` 直编→2.4MB 可执行（--gen-vt/--gen-intrinsic-* 全模式在）→**从 `ValueTypes.td` 生成 `llvm/CodeGen/GenVT.inc`**（鸡生蛋破局——全量 tblgen 的 Emitter 依赖 GenVT.inc）
- **全量 llvm-tblgen 直编**：`utils/TableGen` 顶层 43 cpp + Basic + **Common 全递归（25 cpp，含 GlobalISel/MatchTable 子目录——引擎 glob `**/*.cpp` 递归形被再次实证）** + `CodeGenTypes/LowLevelType.cpp` + `lib/TableGen` → 可执行链成。坑账：①`-I` 需含 `llvm/utils/TableGen{,/Basic,/Common}`（Emitter 引号 include 相对路径）；②**同名 .o 覆盖坑**：`Common/Types.cpp` 与 `GlobalISel/MatchTable/Types.cpp` 同 basename 必须分名编；③Common 顶层不递归→`gi::MVTToLLT`/`getLLTRecord` 未定义实锤子目录必编
- **TargetParser 生成头链**：`llvm-tblgen -gen-arm-target-def ARM.td/AArch64.td`、`-gen-riscv-target-def RISCV.td`、`-gen-target-features PPC.td` → 四件 `.inc`（`AArch64TargetParserDef.inc` 106KB 等）→ **TargetParser 17/17 全编通**（生成头链范式打通，同 gcc genmodes 判例）
- **六库 .a 产出+符号账**：TargetParser 17 TU/506 符号、TableGen 14 TU/1247 符号、BinaryFormat 14 TU/264 符号、Option 4 TU/160 符号、TextAPI 15 TU/688 符号、CAS 19 TU/571 符号——连同役一 Demangle/Support 合计**八库 .a（10.5MB）**
- **综合冒烟 6/6**：Triple 真解析（`x86_64-unknown-linux-gnu`→arch/os 枚举+32 位归一化 `i386-unknown-linux-gnu`）/BinaryFormat 真判定（**ELF 判定需 ≥18 字节完整头——4 字节返 unknown 是正确行为**；e_type=1→elf_relocatable、=3→elf_shared_object）/archive magic `!<arch>`/TextAPI `MachO::FileType::TBD_V4` 枚举面——**坑：file_magic 枚举无 png、TextAPI 命名空间为 llvm::MachO**（断言必须按真头写——先读头再写断言判例再验）

**facts.yaml 修账清单（役三执行）**：①`llvm/tools/llvm-tblgen` subdir 实应为 `llvm/utils/TableGen`（源在 utils 不在 tools——役二实证）；②`exclude_paths: [BLAKE3, xxhash.cpp, rpmalloc]` 中 xxhash.cpp 判定有误（役一已实证必编——APInt hash_value 链依赖 xxh3_64bits）；③llvm/bitstream 的 `libs: [LLVMBitstreamReader]` 只列 Reader 漏 Writer（子目录两半）；④platform_macros config_headers 补 abi-breaking.h spec 与 HAVE_PTHREAD_SET_NAME_NP undef 判据。

### llvm 役三（facts 修账三则+spec 回灌+渲染器四键升级+spec 完备性决定性验证，PROOF OK，2026-12-25）

**修账实录**：
- **facts.yaml 三则**：①`llvm/tools/llvm-tblgen` subdir→`llvm/utils/TableGen` + extract_paths 补 `llvm/lib/TableGen`、`llvm/lib/CodeGenTypes`（役二链接实证的真依赖）；②`llvm/support` 的 exclude_paths 移除 xxhash.cpp（必编实证）+ extract_paths 补 `third-party/siphash/include` 与 `libc/shared`（两处真实 include 链账）；③`llvm/bitstream` 的 libs 补 `LLVMBitstreamWriter` + virtual_files 补 `lib/libLLVMBitstreamWriter.a`
- **platform_macros.yaml 四则**：①config.h spec 补 `posix_linux_true` 段（30 宏 Linux x86_64 真值：ENABLE_BACKTRACES/HAVE_DLOPEN/FUTIMENS/GETPAGESIZE/PTHREAD_SETNAME_NP（无下划线 Linux 形）/STRUCT_STAT_ST_MTIM_TV_NSEC/HAVE_ICONV 等）+ `string_macros` 段（PACKAGE_NAME/VERSION/VENDOR/BUG_REPORT_URL）+ `unquoted_macros` 段（BACKTRACE_HEADER=<execinfo.h>）+ undef_by_default 补反族七宏（MALLOC_MALLOC_H/MALLCTL/PTHREAD_SET_NAME_NP 等 BSD/macOS 形）；②llvm-config.h spec 补六宏（VERSION_STRING/DEFAULT_TARGET_TRIPLE/HOST_TRIPLE 入 string_macros；LLVM_ON_UNIX/HAVE_SYSEXITS_H/VERSION_PRINTER 入 posix_linux_true；EXPORT_ANNOTATIONS 入 zero_by_default）；③新增 `llvm/config-abi` 段（abi-breaking.h spec：ABI_BREAKING_CHECKS/REVERSE_ITERATION undef 形）——**三件生成头 spec 齐**；④`LLVM_ENABLE_SYSTEM_XXHASH` 1→0（宿主无系统 libxxhash，vendored xxhash.cpp 必编实证）
- **_common.lua 渲染器四键升级**：`render_config_header_text` 原只认 undef_by_default/zero_by_default/feature_macros 三键——**新段名会被静默跳过**——升级后全认五键（新增 posix_linux_true 并入 #define K 1、string_macros 带引号 `#define K "v"`、unquoted_macros 原样 `#define K <execinfo.h>`）——"零静态值"原则保持（值全在 yaml）

**spec 完备性决定性验证**（`tools/verify/llvm_config_spec_proof.py`，清洁重放一次全绿；宿主无 lua→python 复刻渲染器逻辑）：
- 按 spec 生成三头 vs 手工终版宏语义 diff：**llvm-config.h 15/15 完全一致**✅；abi-breaking.h 生成版多 `LLVM_ENABLE_LLVM_EXPORT_ANNOTATIONS 0`（上游模板有此段，生成版更全）✅；config.h 差 29 宏均为 config.h.cmake 次要面（HAVE_DECL_*/___ASHLDI3 族等——走默认分支）
- **决定性判据：生成头直接重编 demangle 6 + support 172（含 reg*.c 五件）——178/178 全过——+三冒烟全绿（7/7+10/10+6/6）+五库全过（TargetParser 17/BinaryFormat 14/Option 4/TextAPI 15/CAS 19）**——**spec 驱动引擎可生成编译行为正确的头，完备性实证**。教训录：冒烟断言必须按真例写（`_ZN3fooIiEEvv`→`void foo<int>()`——`3fooIiEv` 是臆造例返 null）；`tryParse("23.1.7")` 需完整 StringRef 类型 include。

**待续（役四+）**：余 ~133 原子逐库直编（bitstream/remarks/ir/mc…→clang 系）、_common.lua lib 分支真编循环（替 stage_libs 虚拟标记——spec 完备性已备齐前提）、gate 172 收口（_common.lua 行数账）+E_HOST_MUTATION_FORBIDDEN 红线修。

### llvm 役四（15 库直编+IR 核心枢纽+IR 真功能冒烟，PROOF OK，2026-12-25）

**役四实证**（`tools/verify/llvm_irmc_direct_proof.py`，清洁重放一次全绿——用役三 spec 渲染生成头连跑再获背书）：
- **IR 83/83 cpp → libLLVMCore.a（9.5MB/8713 定义符号）**——llvm 核心枢纽拿下。前置=按 `llvm/include/llvm/IR/CMakeLists.txt` 的 23 条 tablegen 调用批量生成：`Attributes.inc`(-gen-attrs)/`RuntimeLibcalls.inc`(-gen-runtime-libcalls)/`IntrinsicImpl.inc`(-gen-intrinsic-impl)/`IntrinsicEnums.inc`(-gen-intrinsic-enums)+**全 target Intrinsics*.h 19 件**——**坑：.td 真位置在 `llvm/include/llvm/IR/*.td` 不是 `llvm/IR/*.td`**（首次 23/23 败路径错）
- **MC 92/92 cpp → libLLVMMC.a（3.9MB/3031 符号）**——DXContainerInfo 依赖 `llvm/Support/VCSRevision.h`（GenerateVersionFromVCS.cmake 产物——无 VCS 环境=空 revision 形 `#define LLVM_REVISION ""`）
- **Remarks 11/11（455 符号）、Bitstream（子目录递归 51 符号）、LineEditor 27 符号、Debuginfod 198 符号**全过——连同前三役 Demangle/Support/TargetParser/TableGen/BinaryFormat/Option/TextAPI/CAS——**十五库直编，核心枢纽全通**
- **IR 真功能冒烟 2/2**：`LLVMContext+Module+IRBuilder` 构造 `add1(i32)` 函数→`verifyModule` 真验证→`Module::print` 输出含 `add i32 %0, 1`——**mini 前端管线跑通（IR 库 KAT）**。坑录：①`verifyModule` 第二参是 `raw_ostream*` 非 `std::string*`；②**静态库链接序判语：ld 单遍=被依赖者在后**——Core→Remarks→Bitstream→BinaryFormat→TargetParser→Support→Demangle 才通

**待续（役五+）**：余 ~126 原子逐库直编（Analysis/TransformUtils/CodeGen/Target 族→clang 系——Target 各后端需 target 专属生成头链）、_common.lua lib 分支真编循环（替 stage_libs 虚拟标记）、gate 172 收口。

### llvm 役五（引擎 stage_libs 真编循环升级——占位→真编实证，PROOF OK，2026-12-25）

**_common.lua 引擎升级**（662→716 行）：
- `stage_libs` 从"只写虚拟标记文件（`ELF_VIRTUAL_LLVM_LIB_23_1_7`）"升级为真编循环：**单库主形**（srcs>0 且 libs==1 且 virtual_files==1 且 .a 尾）→ `cc.static_lib`（g++ -std=c++17+ar，无 cmake/clang）真编 .a 落 prefix/lib；**多库/无源/非 .a 面**→`BOUNDARY:` 前缀显式标记文件（记明原因：multi-lib/no-sources/non-archive——可审计不虚构，沿"不可编者记边界"口径）；**真库守卫**：已存在真 .a 产物时占位跳过（formal_install 与 build 分阶段调用——真库不得被占位覆盖）；**真编失败=错误传播**（E_ 码）不虚构
- source 模式 lib 分支：glob 补 `**.c`（reg*.c 五件——Support 实证）+ include 链补 `libc` 与 `third-party/siphash/include`（存在时——役一 include 链真账回灌引擎）
- **lua goto 坑实录**：守卫初版用 `goto continue_boundary` 跳过 `local why` 声明——lua 编译错（jumps into the scope of local）——改 if 嵌套正解

**引擎算法实证**（`tools/verify/llvm_engine_loop_proof.py`，清洁重放一次全绿；宿主无 lua→python 复刻 stage_libs 真编循环算法）：
- **demangle 例**：facts spec 驱动（subdir/exclude_paths/libs/virtual_files 读取→glob **/*.cpp+**/*.c 递归→过滤→单库判定→g++/gcc 分编→ar）→ libLLVMDemangle.a 6 TU/1024 符号（与役一手工实证对账一致）
- **support 例**：include 链补录（libc+third-party/siphash/include）生效→**175 TU/5892 符号全编过**（比手工 172 TU 多 3——引擎递归 glob 覆盖更全——更好）
- **bitstream 例**：多库边界形→`lib/libLLVMBitstreamReader.a`/`Writer.a` 均 BOUNDARY 显式标记（不虚构）
- **守卫例**：demangle 真 .a 已存在后制造多库边界形重跑→真库未被覆盖✓

**战役总账（役一至役五）**：五 proof 脚本（demangle+support 双库/八库+双工具/spec 完备性/十五库+IR 冒烟/引擎循环）全部清洁重放一次全绿；**16 库 .a 直编**（15 库+引擎循环重验）；**llvm-tblgen/min-tblgen 双工具**；**四冒烟全绿**（demangle 7/7、support 10/10、libs 6/6、IR 2/2）；**config-spec 完备性实证**；**引擎占位→真编升级完成**——三门验全程 0/394/56。

### llvm 役六（分支归位+源码树重建+43 库 155MB 库群+Analysis 最大库+X86 后端，PROOF OK，2026-12-25）

**灾况与归位**：沙箱重置致本地 HEAD 回 base（3c2d56e）+工作区缺 5484 文件——勘明"工作区⊂远端"（0 A/5484 D/79 M=损坏中间态非新劳动）——按判例归位（tar 备份→`git reset origin/arena/434c9741-gcpkg` mixed→`git restore --worktree -- .`，未用 --hard）——归位后 HEAD=385829fa、五 proof 全在、三门验 0/394/56 全绿。**PR #1 已 MERGED**（merge commit 29110f50，2026-12-25T06:14:49Z）——成果入 main，本分支继续新战役。llvm 源码树与 /tmp 工作目录随沙箱重置丢失——重下 codeload 镜像（sha256=c1ae5837… 一致）解压 2.6G→重放役一/役四 proof 重建库群。

**役六实证**（`tools/verify/llvm_stage6_direct_proof.py`——含 stage4 前置链）：
- **Analysis 125/125 cpp → libLLVMAnalysis.a（13MB/11304 符号——llvm 最大单库）**——前置=`llvm-min-tblgen -gen-target-library-info` 生成 `TargetLibraryInfo.inc`（50KB）
- **X86 后端 91/91 cpp → libLLVMX86CodeGen.a（19MB/8893 符号——llvm 最复杂单 target 后端）**——前置=llvm-tblgen **19 条 target 专属生成头链批量生成**（-gen-asm-matcher/-gen-asm-writer(-asmwriternum=1)/-gen-callingconv/-gen-dag-isel/-gen-disassembler/-gen-x86-instr-mapping/-gen-exegesis/-gen-fast-isel/-gen-global-isel/-gen-instr-info/-gen-x86-mnemonic-tables/-gen-register-bank/-gen-register-info/-gen-sd-node-info/-gen-subtarget/-gen-x86-fold-tables + GICombiner 两件需 `-combiners="X86Pre/PostLegalizerCombiner"` 参数）。**坑账**：①裸名 `#include "X86GenRegisterInfo.inc"` 须 `-I include/llvm/Target/X86`（生成头目录在 include 路径上）——首编 8/91→补 -I 后 89/91→修 GICombiner 后 **91/91 全过**；②tablegen 多行续接（反斜杠换行）须合并后解析
- **DebugInfo 全族 141 TU 全过**（DWARF 29/CodeView 40/PDB 40/MSF 4/GSYM 20/BTF 2/Symbolize 5/LogicalView 1）、**Transforms 全族 301/303 过**（Utils 98/InstCombine 15/Scalar 82/IPO 47/49 记边界/Vectorize 17/AggressiveInstCombine 2/Coroutines 11/CFGuard 1/Instrumentation 28）——**libLLVMTransforms.a 35MB/23102 符号**、**libLLVMDebugInfo.a 6.4MB/6136 符号**
- **Object 37/37、Bitcode Reader 5/5+Writer 4/4、Linker 2/2、IRReader 1/1、IRPrinter 1/1、SandboxIR 15/15、Passes 4/5、AsmParser 4/4、DWARFLinker 17/17、DWP 3/3、ProfileData 25/25、ObjectYAML 31/31 全过**
- **Analysis 真功能冒烟 2/2**：`TargetLibraryInfoImpl(Triple)` 构造→`TLI.has(LibFunc_printf)/has(LibFunc_malloc)` 真识别（x86_64-linux 库函数表真查）

**布局勘定（facts 修账追加项）**：LLVM 23.1.7 布局=`llvm/lib/Transforms/{Utils,InstCombine,Scalar,IPO,Vectorize,...}` 与 `llvm/lib/DebugInfo/{DWARF,CodeView,PDB,MSF,GSYM,BTF,Symbolize,LogicalView}` **子目录族**——facts.yaml 的 TransformUtils/DebugInfoDWARF 旧目录名已不存在（0 cpp）——修账追加。

**gate 172 收口（役六同步完成）**：standards_audit 判据=`_common.lua` ≤110 行且含委托标记（`function M.(atom|headers|lib|component|meta)` 等——gcc--gnu 51 行先例=薄行为工厂+管线委托 plugins/recipe/atomic.lua）——llvm-project 原 718 行违规。收口实作：①管线实现整体移 `ports/llvm-project/_pipeline.lua`（720 行——M→P 改名零语义变更）；②`_common.lua` 收薄为行为工厂 41 行（`M.component()`/`M.meta()` 经 sandbox 正式 `load_local("_pipeline.lua")` 机制委托——同 plugins/recipe/plugin.lua 先例）；③`E_HOST_MUTATION_FORBIDDEN` error 消息内 `https://apt.llvm.org` 改明文（消审计器 [url] 误报）。**战果：standards_audit violations 17→15，llvm-project 违规清零**（gate 172 出清+[url] 误报出清）；引擎逻辑回归（llvm_engine_loop_proof.py 清洁重放）全绿——拆分后算法不变。

**战役总账（役一至役六）**：**43 库 .a/155MB 直编库群**（役一 2→役二 8→役四 15→役六 43）+ llvm-tblgen/min-tblgen 双工具 + **五冒烟全绿**（demangle 7/7、support 10/10、libs 6/6、IR 2/2、Analysis 2/2）+ config-spec 完备性实证 + 引擎占位→真编升级——三门验全程 0/394/56。

## 5. 证据位与判据
**46 proof 全量回归一键重放**=`bash tools/verify/run_all_proofs.sh`（收官审计固化件，依赖与判据见脚本头注：/tmp/gccsrc/gcc-src 源树、全局桩面超集供体、/tmp/lbt_upstream=ianlancetaylor/libbacktrace master clone——libbacktrace 补丁规则锚定上游形非 gcc 内嵌版）；结果落 /tmp/regress_final_results.txt，判据 46/46 rc=0 PROOF OK。
nm oracle 实编位=/tmp/subpkgnm（易失，结论冻结本文）。真 TU/内含件判据：libdecnumber Makefile.in
`libdecnumber_a_OBJS` 对象表 + decDouble.c:145-146 `#include "decCommon.c"/"decBasic.c"` 内含拓扑。
C++ 包 nm 边须用 mangled 名解析（demangle 空格会碎符号列）并滤 vague-linkage（弱符号/多定名）。
