#!/usr/bin/env python3
"""Generate atomic splits for the remaining gcc--gnu sub-packages (task 6).

Follows tools/verify/gen_libiberty_split.py exactly: 1 file = 1 functional unit =
1 atom (G1), justified bundles only (G5), nm-oracle frozen edges, thin assembly
(lib-assembled) keeping the consumer contract. Package registry so each
sub-package lands incrementally.

Usage:
  python3 tools/verify/gen_subpkg_split.py            # emit (idempotent)
  python3 tools/verify/gen_subpkg_split.py --audit    # coverage + edge audit

libdecnumber manifest truth = libdecnumber/Makefile.in (libdecnumber_a_OBJS +
bid ADDITIONAL_OBJS): decNumber/decContext/decimal32/64/128 built from
$(enable_decimal_float)/decimalXX.c (dpd|bid variants); top-level decBasic/
decCommon/decDouble/decQuad/decSingle are include-shared or legacy text NOT in
the archive; decPacked/decExcept/decRound/decLibrary are not built either.
"""

import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FAMILY = os.path.join(ROOT, "ports", "gcc--gnu")
FACTS = os.path.join(FAMILY, "facts.yaml")
PMACROS = os.path.join(FAMILY, "platform_macros.yaml")

GCC_URL = "https://codeload.github.com/gcc-mirror/gcc/tar.gz/refs/tags/releases/gcc-16.2.0"
GCC_SHA = "efcf9975b5714f6bb1c6dcbc083558aa389278ad9af5d92fc52d1097541ee4bc"

# ---------------------------------------------------------------- libdecnumber

DECN_MANIFEST = [
    "decNumber.c", "decContext.c",
    "dpd/decimal32.c", "dpd/decimal64.c", "dpd/decimal128.c",
    "bid/decimal32.c", "bid/decimal64.c", "bid/decimal128.c",
    "bid/bid2dpd_dpd2bid.c", "bid/host-ieee32.c", "bid/host-ieee64.c", "bid/host-ieee128.c",
]

# (name, description, deps, tus)
DECN_UNITS = [
    ("decNumber", "decNumber arbitrary-precision decimal arithmetic (decNumberXXX)", ["decContext"], ["decNumber.c"]),
    ("decContext", "decimal context/rounding/exception state (decContextXXX)", [], ["decContext.c"]),
    ("decimal32-dpd", "decimal32 fixed-size decimal type API, DPD encoding (default variant)", ["decContext", "decNumber", "decimal64-dpd"], ["dpd/decimal32.c"]),
    ("decimal64-dpd", "decimal64 fixed-size decimal type API, DPD encoding (default variant)", ["decContext", "decNumber"], ["dpd/decimal64.c"]),
    ("decimal128-dpd", "decimal128 fixed-size decimal type API, DPD encoding (default variant)", ["decContext", "decNumber", "decimal64-dpd"], ["dpd/decimal128.c"]),
    ("decimal32-bid", "decimal32 fixed-size decimal type API, BID encoding (alternative variant)", ["decContext", "decNumber", "decimal64-bid", "bid2dpd-dpd2bid", "host-ieee32"], ["bid/decimal32.c"]),
    ("decimal64-bid", "decimal64 fixed-size decimal type API, BID encoding (alternative variant)", ["decContext", "decNumber", "bid2dpd-dpd2bid", "host-ieee64"], ["bid/decimal64.c"]),
    ("decimal128-bid", "decimal128 fixed-size decimal type API, BID encoding (alternative variant)", ["decContext", "decNumber", "decimal64-bid", "bid2dpd-dpd2bid", "host-ieee128"], ["bid/decimal128.c"]),
    ("bid2dpd-dpd2bid", "BID<->DPD decimal encoding conversion (bid variant support)", [], ["bid/bid2dpd_dpd2bid.c"]),
    ("host-ieee32", "host IEEE binary32 <-> decimal32 conversion (bid variant support)", [], ["bid/host-ieee32.c"]),
    ("host-ieee64", "host IEEE binary64 <-> decimal64 conversion (bid variant support)", [], ["bid/host-ieee64.c"]),
    ("host-ieee128", "host IEEE binary128 <-> decimal128 conversion (bid variant support)", [], ["bid/host-ieee128.c"]),
]

# frozen nm-oracle edges (variant-consistent resolution of shared API names)
DECN_EDGES = {
    "decNumber": {"decContext"},
    "decimal32-dpd": {"decContext", "decNumber", "decimal64-dpd"},
    "decimal64-dpd": {"decContext", "decNumber"},
    "decimal128-dpd": {"decContext", "decNumber", "decimal64-dpd"},
    "decimal32-bid": {"decContext", "decNumber", "decimal64-bid", "bid2dpd-dpd2bid", "host-ieee32"},
    "decimal64-bid": {"decContext", "decNumber", "bid2dpd-dpd2bid", "host-ieee64"},
    "decimal128-bid": {"decContext", "decNumber", "decimal64-bid", "bid2dpd-dpd2bid", "host-ieee128"},
}

# the assembly keeps the original contract libs:[decnumber] + lib/libdecnumber.a
# over the default (dpd) members; bid consumers assemble their own combination.
DECN_ASSEMBLY = ["decNumber", "decContext", "decimal32-dpd", "decimal64-dpd", "decimal128-dpd"]

DECN_HEADERS = [
    "libdecnumber/dconfig.h", "libdecnumber/decContext.h", "libdecnumber/decContextSymbols.h",
    "libdecnumber/decDPD.h", "libdecnumber/decDPDSymbols.h", "libdecnumber/decNumber.h",
    "libdecnumber/decNumberLocal.h", "libdecnumber/decNumberSymbols.h",
    "libdecnumber/dpd/decimal32.h", "libdecnumber/dpd/decimal32Symbols.h",
    "libdecnumber/dpd/decimal64.h", "libdecnumber/dpd/decimal64Symbols.h",
    "libdecnumber/dpd/decimal128.h", "libdecnumber/dpd/decimal128Symbols.h",
    "libdecnumber/dpd/decimal128Local.h",
    "libdecnumber/bid/bid-dpd.h", "libdecnumber/bid/bid2dpd_dpd2bid.h",
    "libdecnumber/bid/decimal32.h", "libdecnumber/bid/decimal64.h", "libdecnumber/bid/decimal128.h",
    "libdecnumber/bid/decimal128Local.h",
]

# ------------------------------------------------------------------- libcody

CODY_MANIFEST = [
    "buffer.cc", "client.cc", "fatal.cc", "netclient.cc",
    "netserver.cc", "packet.cc", "resolver.cc", "server.cc",
]

CODY_UNITS = [
    ("buffer", "message wire buffer (Cody::Detail::MessageBuffer)", [], ["buffer.cc"]),
    ("client", "client protocol engine (Cody::Client, incl. in-process DirectProcess mode)", ["buffer", "packet", "server"], ["client.cc"]),
    ("fatal", "fatal error reporting with source location (Cody::fatal)", [], ["fatal.cc"]),
    ("netclient", "TCP transport for the client (Cody::NetClient)", [], ["netclient.cc"]),
    ("netserver", "TCP transport for the server (Cody::NetServer)", [], ["netserver.cc"]),
    ("packet", "packet framing (Cody::Packet)", [], ["packet.cc"]),
    ("resolver", "host/port resolution protocol (Cody::Resolver)", ["server"], ["resolver.cc"]),
    ("server", "server protocol engine (Cody::Server)", ["buffer"], ["server.cc"]),
]

# frozen nm-oracle edges (mangled-name oracle; client->server = DirectProcess in-process mode)
CODY_EDGES = {
    "client": {"buffer", "packet", "server"},
    "resolver": {"server"},
    "server": {"buffer"},
}

CODY_HEADERS = ["libcody/cody.hh", "libcody/internal.hh"]

# --------------------------------------------------------------------- libcpp

CPP_MANIFEST = [
    "charset.cc", "directives.cc", "errors.cc", "expr.cc", "files.cc",
    "identifiers.cc", "init.cc", "lex.cc", "line-map.cc", "macro.cc",
    "mkdeps.cc", "pch.cc", "symtab.cc", "traditional.cc",
    "makeucnid.cc", "makeuname2c.cc",
]

CPP_UNITS = [
    ("charset", "character-set/encoding handling (cpp_charset conversion tables)", ["errors", "line-map", "symtab"], ["charset.cc"]),
    ("directives", "preprocessing directive handling (#include/#if dispatch)", ["charset", "errors", "expr", "files", "identifiers", "init", "lex", "line-map", "macro", "mkdeps", "symtab", "traditional"], ["directives.cc"]),
    ("errors", "diagnostic reporting with source location (cpp_error/cpp_warning)", ["line-map"], ["errors.cc"]),
    ("expr", "#if expression evaluation (cpp_classify_number/_cpp_parse_expr)", ["charset", "directives", "errors", "lex", "macro"], ["expr.cc"]),
    ("files", "include file lookup and file stack (_cpp_find_file/cpp_included_from)", ["charset", "directives", "errors", "lex", "line-map", "macro", "mkdeps"], ["files.cc"]),
    ("identifiers", "identifier interning/hash tables (cpp_lookup/_cpp_init_hashtable)", ["directives", "symtab"], ["identifiers.cc"]),
    ("init", "cpp reader lifecycle (cpp_create_reader/cpp_read_main_file)", ["charset", "directives", "expr", "files", "identifiers", "lex", "macro", "mkdeps"], ["init.cc"]),
    ("lex", "tokenizer (_cpp_lex_token/cpp_lex_direct)", ["charset", "directives", "errors", "expr", "identifiers", "init", "line-map", "macro", "symtab"], ["lex.cc"]),
    ("line-map", "source location mapping (linemap_add/linemap_line_num)", ["macro"], ["line-map.cc"]),
    ("macro", "macro expansion (cpp_macro_expand/cpplib token expansion)", ["directives", "errors", "expr", "files", "lex", "line-map", "traditional"], ["macro.cc"]),
    ("mkdeps", "dependency-file generation (mkdeps.c deps_add_dep)", ["charset", "files"], ["mkdeps.cc"]),
    ("pch", "precompiled header support (cpp_read_pch/cpp_write_pch)", ["directives", "errors", "files", "identifiers", "lex", "line-map", "macro", "mkdeps"], ["pch.cc"]),
    ("symtab", "symbol-table primitives shared by the cpp engine", [], ["symtab.cc"]),
    ("traditional", "K&R traditional preprocessor mode (cpp_scan_nooutput traditional lexing)", ["directives", "errors", "lex", "line-map", "macro", "symtab"], ["traditional.cc"]),
]

# generator tools: build-time table producers (kind data payload, gcc-genattr precedent);
# their generated headers (ucnid.h/uname2c.h) ship in the source tree.
CPP_DATA = [
    ("makeucnid", "unicode id table generator (build-time; produces ucnid.h)", ["makeucnid.cc"]),
    ("makeuname2c", "unicode name-to-c table generator (build-time; produces uname2c.h)", ["makeuname2c.cc"]),
]

# frozen nm-oracle edges (mangled-name oracle, vague-linkage filtered)
CPP_EDGES = {
    "charset": {"errors", "line-map", "symtab"},
    "directives": {"charset", "errors", "expr", "files", "identifiers", "init", "lex", "line-map", "macro", "mkdeps", "symtab", "traditional"},
    "errors": {"line-map"},
    "expr": {"charset", "directives", "errors", "lex", "macro"},
    "files": {"charset", "directives", "errors", "lex", "line-map", "macro", "mkdeps"},
    "identifiers": {"directives", "symtab"},
    "init": {"charset", "directives", "expr", "files", "identifiers", "lex", "macro", "mkdeps"},
    "lex": {"charset", "directives", "errors", "expr", "identifiers", "init", "line-map", "macro", "symtab"},
    "line-map": {"macro"},
    "macro": {"directives", "errors", "expr", "files", "lex", "line-map", "traditional"},
    "mkdeps": {"charset", "files"},
    "pch": {"directives", "errors", "files", "identifiers", "lex", "line-map", "macro", "mkdeps"},
    "traditional": {"directives", "errors", "lex", "line-map", "macro", "symtab"},
}

CPP_HEADERS = [
    "libcpp/internal.h", "libcpp/system.h", "libcpp/ucnid.h", "libcpp/uname2c.h",
    "libcpp/generated_cpp_wcwidth.h",
    "libcpp/include/cpplib.h", "libcpp/include/label-text.h",
    "libcpp/include/line-map.h", "libcpp/include/mkdeps.h",
    "libcpp/include/rich-location.h", "libcpp/include/symtab.h",
    "gcc/config/i386/cpuid.h",
]

# cross-package nm-oracle edges (libcpp units -> libiberty units providing their undefineds;
# frozen from the mangled-name oracle over compiled objects). Rendered into
# features.yaml consume_dependencies as ports/gcc--gnu/libiberty-<unit>.
CPP_EXTERNAL = {
    "charset": ["hex", "safe-ctype", "xmalloc"],
    "directives": ["filename-cmp", "obstack", "safe-ctype", "xmalloc", "xmemdup", "xstrdup", "xvasprintf"],
    "errors": ["xstrerror"],
    "expr": ["hex", "safe-ctype", "xmalloc"],
    "files": ["filename-cmp", "fopen-unlocked", "hashtab", "lbasename", "lrealpath", "md5", "obstack", "safe-ctype", "xmalloc", "xstrdup"],
    "identifiers": ["obstack", "xmalloc"],
    "init": ["obstack", "xmalloc"],
    "lex": ["safe-ctype", "xmalloc"],
    "line-map": ["filename-cmp", "hashtab", "xmalloc", "xstrdup"],
    "macro": ["lbasename", "safe-ctype", "xmalloc"],
    "mkdeps": ["filename-cmp", "lbasename", "safe-ctype", "xmalloc", "xstrdup"],
    "pch": ["hashtab", "xmalloc", "xmemdup"],
    "symtab": ["obstack", "xmalloc"],
    "traditional": ["safe-ctype", "xmalloc"],
}

# --------------------------------------------------------------------- libcc1
# Oracle = Makefile.am real construction (3 products): shared_source =
# callbacks+connection+marshall (G5 mutual-call bundle -> atom proto; marshall-cp.hh
# header only); libcc1plugin.la = libcc1plugin+context+shared; libcp1plugin.la =
# libcp1plugin+context+shared; libcc1.la = findcomp+libcc1+libcp1+compiler+names+shared.
# nm-frozen oracle edges (8 clean TUs): compiler->{findcomp}; libcc1->{names,proto};
# libcp1->{names,proto}; proto/names/findcomp intra-only. findcomp->regex (xregexec)
# is OUTSIDE iberty_prov.json (regex.c needs xregex.h) - hand-frozen to libiberty-regex.
# Boundary TU cluster (same class as genoptions/genconditions): context/libcc1plugin/
# libcp1plugin reach the GENERATED chain gcc-plugin.h->system.h->coretypes.h->
# backend.h->insn-modes.h; facts-emitted, compile-deferred (damage ledger §compile-deferred).
CC1_MANIFEST = [
    "callbacks.cc", "connection.cc", "marshall.cc", "names.cc", "findcomp.cc",
    "compiler.cc", "libcc1.cc", "libcp1.cc", "context.cc", "libcc1plugin.cc",
    "libcp1plugin.cc",
]

CC1_UNITS = [
    ("proto", "cc1 plugin wire protocol: callbacks+connection+marshall (G5 mutual-call bundle)",
     [], ["callbacks.cc", "connection.cc", "marshall.cc"]),
    ("names", "cc1 protocol method-name tables (names.cc, from gcc-c-fe.def)", [], ["names.cc"]),
    ("findcomp", "compiler executable discovery (findcomp.cc)", [], ["findcomp.cc"]),
    ("compiler", "compiler process management (compiler.cc)", ["findcomp"], ["compiler.cc"]),
    ("libcc1", "cc1 client library entry, C frontend vtable (libcc1.cc)", ["names", "proto"], ["libcc1.cc"]),
    ("libcp1", "cp1 client library entry, C++ frontend vtable (libcp1.cc)", ["names", "proto"], ["libcp1.cc"]),
    ("context", "plugin context management (context.cc) - boundary TU (insn-modes.h chain)",
     ["proto"], ["context.cc"]),
    ("libcc1plugin", "cc1 C plugin entry (libcc1plugin.cc) - boundary TU",
     ["context", "proto"], ["libcc1plugin.cc"]),
    ("libcp1plugin", "cp1 C++ plugin entry (libcp1plugin.cc) - boundary TU",
     ["context", "proto"], ["libcp1plugin.cc"]),
]

CC1_EDGES = {
    "compiler": {"findcomp"},
    "libcc1": {"names", "proto"},
    "libcp1": {"names", "proto"},
}

CC1_EXTERNAL = {
    "proto": ["hashtab", "xmalloc"],
    "findcomp": ["regex"],
    "compiler": ["concat", "xstrdup"],
    # plugin-side boundary TUs link the full libiberty (Makefile LIBADD; per-unit split
    # not oracle-verifiable) - frozen at the assembly-port level:
    "context": ["ports/gcc--gnu/libiberty"],
    "libcc1plugin": ["ports/gcc--gnu/libiberty"],
    "libcp1plugin": ["ports/gcc--gnu/libiberty"],
}

CC1_HEADERS = [
    "libcc1/callbacks.hh", "libcc1/compiler-name.hh", "libcc1/compiler.hh",
    "libcc1/connection.hh", "libcc1/context.hh", "libcc1/deleter.hh",
    "libcc1/findcomp.hh", "libcc1/gdbctx.hh", "libcc1/marshall-cp.hh",
    "libcc1/marshall.hh", "libcc1/names.hh", "libcc1/rpc.hh", "libcc1/status.hh",
    "libcc1/libcc1.sym", "libcc1/libcc1plugin.sym", "libcc1/libcp1plugin.sym",
    "include/gcc-c-fe.def", "include/gcc-cp-fe.def",
]

# --------------------------------------------------------------------- libssp
# Oracle = Makefile.am real construction (2 products): libssp.la = ssp.c + 14
# *-chk.c fortify wrappers; libssp_nonshared.la = ssp-local.c (HAVE_HIDDEN_VISIBILITY
# guard). nm-frozen edges (all 16 TUs compile clean): the __chk_fail wrappers and
# ssp-local depend on ssp (__chk_fail/__stack_chk_fail); all other undefineds are
# libc (ZERO cross-family edges). ssp.h is configure-generated from ssp/ssp.h.in
# (single substitution @ssp_have_usable_vsnprintf@ -> define) - staged as a
# documented generated-header stand-in in the proof.
SSP_MANIFEST = [
    "ssp.c", "gets-chk.c", "memcpy-chk.c", "memmove-chk.c", "mempcpy-chk.c",
    "memset-chk.c", "snprintf-chk.c", "sprintf-chk.c", "stpcpy-chk.c",
    "strcat-chk.c", "strcpy-chk.c", "strncat-chk.c", "strncpy-chk.c",
    "vsnprintf-chk.c", "vsprintf-chk.c", "ssp-local.c",
]

SSP_UNITS = [
    ("ssp", "stack-protector failure handling (__stack_chk_fail/__chk_fail/guard setup)", [], ["ssp.c"]),
    ("gets-chk", "fortified gets wrapper (__gets_chk)", ["ssp"], ["gets-chk.c"]),
    ("memcpy-chk", "fortified memcpy wrapper (__memcpy_chk)", ["ssp"], ["memcpy-chk.c"]),
    ("memmove-chk", "fortified memmove wrapper (__memmove_chk)", [], ["memmove-chk.c"]),
    ("mempcpy-chk", "fortified mempcpy wrapper (__mempcpy_chk)", [], ["mempcpy-chk.c"]),
    ("memset-chk", "fortified memset wrapper (__memset_chk)", ["ssp"], ["memset-chk.c"]),
    ("snprintf-chk", "fortified snprintf wrapper (__snprintf_chk)", [], ["snprintf-chk.c"]),
    ("sprintf-chk", "fortified sprintf wrapper (__sprintf_chk)", [], ["sprintf-chk.c"]),
    ("stpcpy-chk", "fortified stpcpy wrapper (__stpcpy_chk)", ["ssp"], ["stpcpy-chk.c"]),
    ("strcat-chk", "fortified strcat wrapper (__strcat_chk)", ["ssp"], ["strcat-chk.c"]),
    ("strcpy-chk", "fortified strcpy wrapper (__strcpy_chk)", ["ssp"], ["strcpy-chk.c"]),
    ("strncat-chk", "fortified strncat wrapper (__strncat_chk)", [], ["strncat-chk.c"]),
    ("strncpy-chk", "fortified strncpy wrapper (__strncpy_chk)", [], ["strncpy-chk.c"]),
    ("vsnprintf-chk", "fortified vsnprintf wrapper (__vsnprintf_chk)", [], ["vsnprintf-chk.c"]),
    ("vsprintf-chk", "fortified vsprintf wrapper (__vsprintf_chk)", [], ["vsprintf-chk.c"]),
    ("ssp-local", "hidden-visibility __stack_chk_fail_local entry (libssp_nonshared.la product)", ["ssp"], ["ssp-local.c"]),
]

SSP_EDGES = {
    "gets-chk": {"ssp"}, "memcpy-chk": {"ssp"}, "memset-chk": {"ssp"},
    "stpcpy-chk": {"ssp"}, "strcat-chk": {"ssp"}, "strcpy-chk": {"ssp"},
    "ssp-local": {"ssp"},
}

SSP_EXTERNAL = {}   # every remaining undefined is libc

SSP_HEADERS = [
    "libssp/ssp/ssp.h.in", "libssp/ssp/stdio.h", "libssp/ssp/string.h", "libssp/ssp/unistd.h",
    "libssp/libtool-version",
]

# --------------------------------------------------------------------- libvtv
# Oracle = Makefile.am real construction: vtv_sources = vtv_start.c + vtv_malloc.cc
# + vtv_rts.cc + vtv_utils.cc + vtv_end.c (vtv_start.c/vtv_end.c symlinked from
# libgcc/ at build; vtv_fail.cc ships in tree but is NOT compiled - its vtv_fail
# lives in vtv_rts.cc). Conditionals: obstack.c into libvtv only under
# VTV_NO_OBSTACK (default off -> the obstack cross edge to libiberty-obstack);
# vtv_stubs.cc + libvtv_stubs.la only under VTV_CYGMIN. nm-frozen edges (5/5
# compile clean): vtv_start/vtv_end->vtv-rts (__VLTChangePermission);
# vtv-malloc->vtv-utils (log API); vtv-rts->{vtv-malloc,vtv-utils} (alloc API,
# counters, failure log). vtv-malloc EXT -> libiberty obstack (_obstack_begin/
# _obstack_newchunk/obstack_alloc_failed_handler); rest = libc/pthread/dl.
VTV_MANIFEST = [
    "vtv_start.c", "vtv_malloc.cc", "vtv_rts.cc", "vtv_utils.cc", "vtv_end.c",
]

VTV_UNITS = [
    ("start", "vtable-map section start marker (vtv_start.c, symlinked from libgcc/)", ["rts"], ["vtv_start.c"]),
    ("malloc", "vtv mmap allocator with obstack arenas (vtv_malloc.cc)", ["utils"], ["vtv_malloc.cc"]),
    ("rts", "vtable verification runtime core (vtv_rts.cc)", ["malloc", "utils"], ["vtv_rts.cc"]),
    ("utils", "verification failure logging (vtv_utils.cc)", [], ["vtv_utils.cc"]),
    ("end", "vtable-map section end marker (vtv_end.c, symlinked from libgcc/)", ["rts"], ["vtv_end.c"]),
]

VTV_EDGES = {
    "start": {"rts"},
    "end": {"rts"},
    "malloc": {"utils"},
    "rts": {"malloc", "utils"},
}

VTV_EXTERNAL = {
    "malloc": ["obstack"],   # libiberty obstack (VTV_NO_OBSTACK conditional compiles it in-tree)
}

VTV_HEADERS = [
    "libvtv/vtv_map.h", "libvtv/vtv_malloc.h", "libvtv/vtv_fail.h",
    "libvtv/vtv_set.h", "libvtv/vtv_utils.h", "libvtv/vtv_rts.h",
    "libgcc/vtv_start.c", "libgcc/vtv_end.c",
]

# --------------------------------------------------------------------- libobjc
# Oracle = Makefile.in real construction (hand-written, no Makefile.am):
# OBJC_SOURCE_FILES (5 .m) + C_SOURCE_FILES (19 .c); OBJS_GC = same TUs with
# -DGC (G6 configuration variant = mode, not atoms). The 16 C TUs compile clean
# with -DUSED_FOR_TARGET (coretypes.h:495 guards the generated chain) +
# libgcc/unwind-pe.h (exception.c). Boundary TU cluster (8): encoding/sendmsg/thr
# reach the GENERATED tm.h chain + runtime-info.h (cc1obj -print-objc-runtime-info
# query); the 5 .m need the ObjC frontend cc1obj itself. nm-frozen edges (16 clean
# TUs, boundary members attributed by definition site): class->{init,error,memory,
# sarray,thr}; init->{class,selector,protocols,objc-sync,error,memory,hash,
# accessors,sendmsg,thr,linking}; selector->{init,memory,hash,sarray,sendmsg,
# encoding,thr}; etc. All remaining undefineds are libc/pthread.
OBJC_MANIFEST = [
    "NXConstStr.m", "Object.m", "Protocol.m", "accessors.m", "linking.m",
    "class.c", "encoding.c", "error.c", "gc.c", "hash.c", "init.c", "ivars.c",
    "memory.c", "methods.c", "nil_method.c", "objc-foreach.c", "objc-sync.c",
    "objects.c", "protocols.c", "sarray.c", "selector.c", "sendmsg.c", "thr.c",
    "exception.c",
]

OBJC_UNITS = [
    ("NXConstStr", "NXConstantString class (NXConstStr.m) - boundary TU (cc1obj)", [], ["NXConstStr.m"]),
    ("Object", "Object root class (Object.m) - boundary TU (cc1obj)", [], ["Object.m"]),
    ("Protocol", "Protocol class (Protocol.m) - boundary TU (cc1obj)", [], ["Protocol.m"]),
    ("accessors", "property accessor synthesis (accessors.m) - boundary TU (cc1obj)", [], ["accessors.m"]),
    ("linking", "module linking hook (linking.m) - boundary TU (cc1obj)", [], ["linking.m"]),
    ("class", "class layout/registration (class.c)", ["init", "error", "memory", "sarray", "thr"], ["class.c"]),
    ("encoding", "type-encoding parser (encoding.c) - boundary TU (tm.h chain)", [], ["encoding.c"]),
    ("error", "error reporting (error.c)", [], ["error.c"]),
    ("gc", "Boehm GC hooks (gc.c)", [], ["gc.c"]),
    ("hash", "pointer hash tables (hash.c)", ["memory"], ["hash.c"]),
    ("init", "runtime bootstrap (init.c)",
     ["class", "selector", "protocols", "objc-sync", "error", "memory", "hash",
      "accessors", "sendmsg", "thr", "linking"], ["init.c"]),
    ("ivars", "instance-variable layout (ivars.c)", ["class", "memory"], ["ivars.c"]),
    ("memory", "allocator wrappers (memory.c)", ["error"], ["memory.c"]),
    ("methods", "method list management (methods.c)", ["init", "class", "thr"], ["methods.c"]),
    ("nil_method", "nil receiver stub (nil_method.c)", [], ["nil_method.c"]),
    ("objc-foreach", "object enumeration (objc-foreach.c)", ["error"], ["objc-foreach.c"]),
    ("objc-sync", "@synchronized support (objc-sync.c)", ["memory", "thr"], ["objc-sync.c"]),
    ("objects", "object helpers (objects.c)", ["memory"], ["objects.c"]),
    ("protocols", "protocol registry (protocols.c)", ["init", "hash", "class", "selector", "thr"], ["protocols.c"]),
    ("sarray", "sparse array dispatch tables (sarray.c)", ["init", "memory", "thr"], ["sarray.c"]),
    ("selector", "selector registry (selector.c)",
     ["init", "memory", "hash", "sarray", "sendmsg", "encoding", "thr"], ["selector.c"]),
    ("sendmsg", "message dispatch core (sendmsg.c) - boundary TU (runtime-info.h)", [], ["sendmsg.c"]),
    ("thr", "thread system (thr.c) - boundary TU (tm.h chain)", [], ["thr.c"]),
    ("exception", "ObjC exception personality (exception.c)", ["class"], ["exception.c"]),
]

OBJC_EDGES = {
    "class": {"init", "error", "memory", "sarray", "thr"},
    "hash": {"memory"},
    "init": {"class", "selector", "protocols", "objc-sync", "error", "memory", "hash",
             "accessors", "sendmsg", "thr", "linking"},
    "ivars": {"class", "memory"},
    "memory": {"error"},
    "methods": {"init", "class", "thr"},
    "objc-foreach": {"error"},
    "objc-sync": {"memory", "thr"},
    "objects": {"memory"},
    "protocols": {"init", "hash", "class", "selector", "thr"},
    "sarray": {"init", "memory", "thr"},
    "selector": {"init", "memory", "hash", "sarray", "sendmsg", "encoding", "thr"},
    "exception": {"class"},
}

OBJC_EXTERNAL = {}   # remaining undefineds = libc/pthread

OBJC_HEADERS = [
    "libobjc/objc/NXConstStr.h", "libobjc/objc/Object.h", "libobjc/objc/Protocol.h",
    "libobjc/objc/message.h", "libobjc/objc/objc-decls.h", "libobjc/objc/objc-exception.h",
    "libobjc/objc/objc-sync.h", "libobjc/objc/objc.h", "libobjc/objc/runtime.h",
    "libobjc/objc/thr.h",
    "libobjc/objc-private/accessors.h", "libobjc/objc-private/common.h",
    "libobjc/objc-private/error.h", "libobjc/objc-private/hash.h",
    "libobjc/objc-private/module-abi-8.h", "libobjc/objc-private/objc-list.h",
    "libobjc/objc-private/objc-sync.h", "libobjc/objc-private/protocols.h",
    "libobjc/objc-private/runtime.h", "libobjc/objc-private/sarray.h",
    "libobjc/objc-private/selector.h",
    "libgcc/unwind-pe.h", "libgcc/unwind-dw2-fde.h", "libgcc/unwind-generic.h",
]

# --------------------------------------------------------------------- libatomic
# Oracle = Makefile.am real construction: base sources (Makefile names lock.c/
# init.c/fenv.c resolve via ARCH=x86 to config/posix/lock.c + config/x86/init.c +
# config/x86/fenv.c; other archs swap the config/ path) + 11 SIZEOBJS templates
# (load/store/cas/exch/fadd/fsub/fand/fior/fxor/fnand tas) each compiled per
# SIZES (x86_64 probes 1 2 4 8 16 -> -DN=1..16 mode objects) plus, under
# HAVE_IFUNC + ARCH_X86_64, the 16-byte IFUNC alternates <base>_16_1_/_16_2_
# (-DIFUNC_ALT=1|2 -mcx16) - G6 doctrine: one atom per template, size/IFUNC
# variants are modes. nm-frozen edges (21/21 clean): gload->{lock};
# gstore/gcas/gexch->{init,lock}; every template->{init} (__libat_feat1/
# __libat_feat1_init from config/x86/init.c); glfree/lock/init/fenv/fence/flag
# intra-free. Remaining undefineds: libc/pthread + libgcc __atomic_*_16 builtins
# (libgcc atomization comes later in this battle).
ATOMIC_MANIFEST = [
    "gload.c", "gstore.c", "gcas.c", "gexch.c", "glfree.c",
    "config/posix/lock.c", "config/x86/init.c", "config/x86/fenv.c",
    "fence.c", "flag.c",
    "load_n.c", "store_n.c", "cas_n.c", "exch_n.c", "fadd_n.c", "fsub_n.c",
    "fand_n.c", "fior_n.c", "fxor_n.c", "fnand_n.c", "tas_n.c",
]

ATOMIC_UNITS = [
    ("gload", "generic atomic load fallback (gload.c)", ["lock"], ["gload.c"]),
    ("gstore", "generic atomic store fallback (gstore.c)", ["init", "lock"], ["gstore.c"]),
    ("gcas", "generic compare-exchange fallback (gcas.c)", ["init", "lock"], ["gcas.c"]),
    ("gexch", "generic exchange fallback (gexch.c)", ["init", "lock"], ["gexch.c"]),
    ("glfree", "lock-free query (glfree.c)", [], ["glfree.c"]),
    ("lock", "lock-pool fallback (config/posix/lock.c, Makefile name lock.c)", [], ["config/posix/lock.c"]),
    ("init", "CPU feature detection (config/x86/init.c, Makefile name init.c)", [], ["config/x86/init.c"]),
    ("fenv", "floating-point environment guard (config/x86/fenv.c, Makefile name fenv.c)", [], ["config/x86/fenv.c"]),
    ("fence", "memory fences (fence.c)", [], ["fence.c"]),
    ("flag", "lock-free flags (flag.c)", [], ["flag.c"]),
    ("load", "size-templated atomic loads (load_n.c, modes N=1..16 + IFUNC 16_1/16_2)", ["init"], ["load_n.c"]),
    ("store", "size-templated atomic stores (store_n.c, modes N=1..16 + IFUNC 16_1/16_2)", ["init"], ["store_n.c"]),
    ("cas", "size-templated compare-exchange (cas_n.c, modes N=1..16 + IFUNC 16_1/16_2)", ["init"], ["cas_n.c"]),
    ("exch", "size-templated exchanges (exch_n.c, modes N=1..16 + IFUNC 16_1/16_2)", ["init"], ["exch_n.c"]),
    ("fadd", "size-templated fetch-adds (fadd_n.c, modes N=1..16 + IFUNC 16_1/16_2)", ["init"], ["fadd_n.c"]),
    ("fsub", "size-templated fetch-subs (fsub_n.c -> fop_n.c, modes N=1..16 + IFUNC 16_1/16_2)", ["init"], ["fsub_n.c"]),
    ("fand", "size-templated fetch-ands (fand_n.c -> fop_n.c, modes N=1..16 + IFUNC 16_1/16_2)", ["init"], ["fand_n.c"]),
    ("fior", "size-templated fetch-ors (fior_n.c -> fop_n.c, modes N=1..16 + IFUNC 16_1/16_2)", ["init"], ["fior_n.c"]),
    ("fxor", "size-templated fetch-xors (fxor_n.c -> fop_n.c, modes N=1..16 + IFUNC 16_1/16_2)", ["init"], ["fxor_n.c"]),
    ("fnand", "size-templated fetch-nands (fnand_n.c -> fop_n.c, modes N=1..16 + IFUNC 16_1/16_2)", ["init"], ["fnand_n.c"]),
    ("tas", "size-templated test-and-set (tas_n.c, modes N=1..16 + IFUNC 16_1/16_2)", ["init"], ["tas_n.c"]),
]

ATOMIC_EDGES = {
    "gload": {"lock"},
    "gstore": {"init", "lock"},
    "gcas": {"init", "lock"},
    "gexch": {"init", "lock"},
    "load": {"init"},
    "store": {"init"},
    "cas": {"init"},
    "exch": {"init"},
    "fadd": {"init"},
    "fsub": {"init"},
    "fand": {"init"},
    "fior": {"init"},
    "fxor": {"init"},
    "fnand": {"init"},
    "tas": {"init"},
}

ATOMIC_EXTERNAL = {}   # libc/pthread + libgcc __atomic_*_16 builtins (libgcc atomization later)

ATOMIC_HEADERS = [
    "libatomic/libatomic_i.h", "libatomic/host-config.h", "libatomic/auto-config.h.in",
    "libatomic/libatomic.map",
    "libatomic/config/x86/host-config.h", "libatomic/config/posix/lock.c",
    "gcc/config/i386/cpuid.h",
]

# --------------------------------------------------------------------- libitm
# Oracle = Makefile.am real construction (x86_64-linux, config_path = linux/x86
# linux x86 posix generic): libitm_la_SOURCES base 19 (Makefile names resolve via
# vpath: rwlock.cc -> config/linux/rwlock.cc, tls.cc -> config/generic/tls.cc,
# x86_sse/x86_avx/sjlj -> config/x86/*, futex.cc -> config/linux/futex.cc) +
# ARCH_X86 x86_sse.cc(-msse) x86_avx.cc(-mavx) + ARCH_FUTEX futex.cc = 22 TUs
# (sjlj.S compiled as C++ assembler input). AM_CXXFLAGS = -std=gnu++0x
# -funwind-tables -fno-exceptions -fno-rtti -fabi-version=4. nm-frozen edges
# (22/22 clean): beginend is the dispatch hub (->10 units); 19 units have
# intra edges, aatree/query/tls are leaves. Remaining undefineds = libc/pthread/
# C++ runtime. HAVE_AS_AVX config define required by config/x86/x86_avx.cc.
ITM_MANIFEST = [
    "aatree.cc", "alloc.cc", "alloc_c.cc", "alloc_cpp.cc", "barrier.cc",
    "beginend.cc", "clone.cc", "eh_cpp.cc", "local.cc", "query.cc", "retry.cc",
    "useraction.cc", "util.cc", "method-serial.cc", "method-gl.cc", "method-ml.cc",
    "config/linux/rwlock.cc", "config/generic/tls.cc",
    "config/x86/x86_sse.cc", "config/x86/x86_avx.cc", "config/x86/sjlj.S",
    "config/linux/futex.cc",
]

ITM_UNITS = [
    ("aatree", "red-black tree of transactions (aatree.cc)", [], ["aatree.cc"]),
    ("alloc", "transaction data allocator core (alloc.cc)", ["aatree", "util"], ["alloc.cc"]),
    ("alloc_c", "C malloc/free inside transactions (alloc_c.cc)", ["alloc", "util"], ["alloc_c.cc"]),
    ("alloc_cpp", "C++ new/delete inside transactions (alloc_cpp.cc)", ["alloc"], ["alloc_cpp.cc"]),
    ("barrier", "transaction barrier machinery (barrier.cc)", ["util"], ["barrier.cc"]),
    ("beginend", "transaction begin/commit/abort dispatch (beginend.cc)",
     ["aatree", "alloc", "eh_cpp", "local", "method-serial", "retry", "rwlock", "sjlj", "useraction", "util"], ["beginend.cc"]),
    ("clone", "transaction clone machinery (clone.cc)", ["beginend", "method-serial", "rwlock", "util"], ["clone.cc"]),
    ("eh_cpp", "exception handling in transactions (eh_cpp.cc)", ["aatree", "alloc"], ["eh_cpp.cc"]),
    ("local", "per-thread transaction state (local.cc)", ["tls", "util"], ["local.cc"]),
    ("query", "transaction queries (query.cc)", [], ["query.cc"]),
    ("retry", "retry/method selection (retry.cc)",
     ["beginend", "method-gl", "method-ml", "method-serial", "rwlock", "util"], ["retry.cc"]),
    ("useraction", "user commit/undo actions (useraction.cc)", ["util"], ["useraction.cc"]),
    ("util", "library utilities (util.cc)", [], ["util.cc"]),
    ("method-serial", "serial-irrevocable TM method (method-serial.cc)", ["beginend", "rwlock", "util"], ["method-serial.cc"]),
    ("method-gl", "global-lock TM method (method-gl.cc)", ["beginend", "util"], ["method-gl.cc"]),
    ("method-ml", "multi-lock TM method (method-ml.cc)", ["beginend", "util"], ["method-ml.cc"]),
    ("rwlock", "rwlock abstraction (config/linux/rwlock.cc, Makefile name rwlock.cc)", ["beginend", "futex"], ["config/linux/rwlock.cc"]),
    ("tls", "thread-local storage access (config/generic/tls.cc, Makefile name tls.cc)", [], ["config/generic/tls.cc"]),
    ("x86_sse", "SSE memcpy TM variants (config/x86/x86_sse.cc, -msse)", ["local"], ["config/x86/x86_sse.cc"]),
    ("x86_avx", "AVX memcpy TM variants (config/x86/x86_avx.cc, -mavx)", ["local"], ["config/x86/x86_avx.cc"]),
    ("sjlj", "setjmp/longjmp transaction support (config/x86/sjlj.S)", ["beginend"], ["config/x86/sjlj.S"]),
    ("futex", "linux futex implementation (config/linux/futex.cc, Makefile name futex.cc)", ["util"], ["config/linux/futex.cc"]),
]

ITM_EDGES = {
    "alloc": {"aatree", "util"},
    "alloc_c": {"alloc", "util"},
    "alloc_cpp": {"alloc"},
    "barrier": {"util"},
    "beginend": {"aatree", "alloc", "eh_cpp", "local", "method-serial", "retry", "rwlock", "sjlj", "useraction", "util"},
    "clone": {"beginend", "method-serial", "rwlock", "util"},
    "eh_cpp": {"aatree", "alloc"},
    "local": {"tls", "util"},
    "retry": {"beginend", "method-gl", "method-ml", "method-serial", "rwlock", "util"},
    "useraction": {"util"},
    "method-serial": {"beginend", "rwlock", "util"},
    "method-gl": {"beginend", "util"},
    "method-ml": {"beginend", "util"},
    "rwlock": {"beginend", "futex"},
    "x86_sse": {"local"},
    "x86_avx": {"local"},
    "futex": {"util"},
    "sjlj": {"beginend"},
}

ITM_EXTERNAL = {}   # libc/pthread/C++ runtime only

ITM_HEADERS = [
    "libitm/libitm.h", "libitm/libitm_i.h", "libitm/common.h", "libitm/dispatch.h",
    "libitm/containers.h", "libitm/aatree.h", "libitm/libitm.map",
    "libitm/config/x86/target.h", "libitm/config/linux/futex.h",
    "libitm/config/linux/futex_bits.h", "libitm/config/linux/rwlock.h",
    "libitm/config/posix/rwlock.cc", "libitm/local_atomic",
]

PACKAGES = {
    "libdecnumber": {
        "units": DECN_UNITS,
        "manifest": DECN_MANIFEST,
        "edges": DECN_EDGES,
        "assembly": DECN_ASSEMBLY,
        "contract_lib": "decnumber",
        "headers": DECN_HEADERS,
        "desc": "GNU libdecnumber (decimal floating-point support subset)",
        "manifest_note": "libdecnumber/Makefile.in libdecnumber_a_OBJS + bid ADDITIONAL_OBJS (enable_decimal_float=dpd|bid), split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "libcody": {
        "units": CODY_UNITS,
        "manifest": CODY_MANIFEST,
        "edges": CODY_EDGES,
        "assembly": [n for n, _d, _dep, _t in CODY_UNITS],
        "contract_lib": "cody",
        "headers": CODY_HEADERS,
        "desc": "GCC server-mode protocol library (Cody)",
        "manifest_note": "libcody/Makefile.in objects (buffer/client/fatal/netclient/netserver/packet/resolver/server), split per G1 unit by tools/verify/gen_subpkg_split.py",
        "cspec_defines": ["HAVE_CONFIG_H", "IN_GCC", "SRCDIR=\"libcody\""],  # fatal.cc SRCDIR source-location string
    },
    "libcpp": {
        "units": CPP_UNITS,
        "data_units": CPP_DATA,
        "manifest": CPP_MANIFEST,
        "edges": CPP_EDGES,
        "assembly": [n for n, _d, _dep, _t in CPP_UNITS],
        "contract_lib": "cpp",
        "assembly_libs": ["cpplib"],   # consumer contract: libs:[cpplib] + lib/libcpp.a preserved
        "headers": CPP_HEADERS,
        "include_subdirs": ["include", "libcpp/include"],  # cpplib.h lives in libcpp/include/
        "external": CPP_EXTERNAL,       # cross-package nm-oracle edges -> libiberty units
        "external_family": "libiberty",
        "desc": "GNU C preprocessor library (cpplib)",
        "manifest_note": "libcpp/Makefile.in objects (14 engine TUs) + 2 build-time generators (makeucnid/makeuname2c, kind data), split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "libcc1": {
        "units": CC1_UNITS,
        "manifest": CC1_MANIFEST,
        "edges": CC1_EDGES,
        "assembly": ["proto", "names", "findcomp", "compiler", "libcc1", "libcp1"],
        "contract_lib": "cc1",
        "assembly_libs": ["cc1"],
        "assembly_virtual_files": ["lib/libcc1.so"],   # Makefile.am libcc1.la product
        "headers": CC1_HEADERS,
        "include_subdirs": ["include"],
        "external": CC1_EXTERNAL,
        "external_family": "libiberty",
        "desc": "cc1 client runtime library (libcc1.la core shared by libcc1plugin.la/libcp1plugin.la)",
        "manifest_note": "libcc1/Makefile.am real construction: shared_source (callbacks+connection+marshall -> atom proto) + libcc1.la objects (findcomp+libcc1+libcp1+compiler+names), 3 plugin-side TUs (context/libcc1plugin/libcp1plugin) boundary catalogued, split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "libssp": {
        "units": SSP_UNITS,
        "manifest": SSP_MANIFEST,
        "edges": SSP_EDGES,
        "assembly": [n for n, _d, _dep, _t in SSP_UNITS if n != "ssp-local"],
        "contract_lib": "ssp",
        "assembly_libs": ["ssp"],
        "assembly_virtual_files": ["lib/libssp.so.0"],   # preserved consumer contract
        "headers": SSP_HEADERS,
        "include_subdirs": [],
        "external": SSP_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU stack-protector and _FORTIFY_SOURCE runtime (libssp)",
        "manifest_note": "libssp/Makefile.am real construction: libssp.la = ssp.c + 14 *-chk.c fortify wrappers (atom per wrapper); libssp_nonshared.la = ssp-local.c (unit archive doubles as the nonshared product), split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "libvtv": {
        "units": VTV_UNITS,
        "manifest": VTV_MANIFEST,
        "edges": VTV_EDGES,
        "assembly": [n for n, _d, _dep, _t in VTV_UNITS],
        "contract_lib": "vtv",
        "assembly_libs": ["vtv"],
        "assembly_virtual_files": ["lib/libvtv.so.0"],   # preserved consumer contract
        "headers": VTV_HEADERS,
        "include_subdirs": [],
        "external": VTV_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU virtual table verification runtime (libvtv)",
        "manifest_note": "libvtv/Makefile.am real construction: vtv_sources = vtv_start.c+vtv_malloc.cc+vtv_rts.cc+vtv_utils.cc+vtv_end.c (start/end symlinked from libgcc/); vtv_fail.cc in tree but not compiled (vtv_fail lives in vtv_rts.cc); obstack.c only under VTV_NO_OBSTACK (default off: cross edge to libiberty-obstack); vtv_stubs/libvtv_stubs.la only under VTV_CYGMIN, split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "libobjc": {
        "units": OBJC_UNITS,
        "manifest": OBJC_MANIFEST,
        "edges": OBJC_EDGES,
        "assembly": [n for n, _d, _dep, _t in OBJC_UNITS
                     if n not in ("NXConstStr", "Object", "Protocol", "accessors", "linking",
                                  "encoding", "sendmsg", "thr")],
        "contract_lib": "objc",
        "assembly_libs": ["objc"],
        "assembly_virtual_files": ["lib/libobjc.so.4"],   # preserved consumer contract
        "headers": OBJC_HEADERS,
        "include_subdirs": ["include/objc"],
        "external": OBJC_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU Objective-C runtime library (libobjc)",
        "manifest_note": "libobjc/Makefile.in real construction (hand-written): OBJC_SOURCE_FILES (5 .m) + C_SOURCE_FILES (19 .c); OBJS_GC = same TUs with -DGC (G6 config variant = mode); 16 C TUs proven (-DUSED_FOR_TARGET + unwind-pe.h); 8 boundary TUs catalogued, compile-deferred (tm.h chain / runtime-info.h cc1obj query / cc1obj for .m), split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "libatomic": {
        "units": ATOMIC_UNITS,
        "manifest": ATOMIC_MANIFEST,
        "edges": ATOMIC_EDGES,
        "assembly": [n for n, _d, _dep, _t in ATOMIC_UNITS],
        "contract_lib": "atomic",
        "assembly_libs": ["atomic"],
        "assembly_virtual_files": ["lib/libatomic.so.1"],   # preserved consumer contract
        "headers": ATOMIC_HEADERS,
        "include_subdirs": [],
        "external": ATOMIC_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU atomic operation runtime library (libatomic)",
        "manifest_note": "libatomic/Makefile.am real construction (x86_64-linux frozen): base gload/gstore/gcas/gexch/glfree + lock.c=config/posix/lock.c + init.c/fenv.c=config/x86/{init,fenv}.c (ARCH=x86 resolution) + fence/flag; 11 SIZEOBJS templates each compiled per SIZES (1 2 4 8 16, -DN=) and, under HAVE_IFUNC+ARCH_X86_64, the 16-byte IFUNC alternates _16_1_/_16_2_ (-DIFUNC_ALT -mcx16) - one atom per template, variants are modes (G6); PARTIAL_VXWORKS and non-x86 config/ selections out of scope, split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "libitm": {
        "units": ITM_UNITS,
        "manifest": ITM_MANIFEST,
        "edges": ITM_EDGES,
        "assembly": [n for n, _d, _dep, _t in ITM_UNITS],
        "contract_lib": "itm",
        "assembly_libs": ["itm"],
        "assembly_virtual_files": ["lib/libitm.so.1"],   # preserved consumer contract
        "headers": ITM_HEADERS,
        "include_subdirs": [],
        "external": ITM_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU Transactional Memory runtime library (libitm)",
        "manifest_note": "libitm/Makefile.am real construction (x86_64-linux, config_path=linux/x86 linux x86 posix generic): base 19 Makefile-named TUs resolved via vpath (rwlock.cc->config/linux/rwlock.cc, tls.cc->config/generic/tls.cc, x86_sse/x86_avx/sjlj->config/x86/*, futex.cc->config/linux/futex.cc) + ARCH_X86 x86_sse.cc(-msse)/x86_avx.cc(-mavx) + ARCH_FUTEX futex.cc = 22 TUs, compiled -std=gnu++0x -funwind-tables -fno-exceptions -fno-rtti -fabi-version=4 (sjlj.S as assembler input); AM_CXXFLAGS needs HAVE_AS_AVX config define; split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
}


def yaml_escape(s):
    return s.replace('"', '\\"')


def unit_tus(pkg, name):
    for n, _desc, _deps, tus in PACKAGES[pkg]["units"]:
        if n == name:
            return tus
    raise KeyError(name)


def emit_facts_block(pkg):
    P = PACKAGES[pkg]
    subs = P.get("include_subdirs", ["include"])
    asm_libs = P.get("assembly_libs", [P["contract_lib"]])
    out = []
    # assembly key FIRST so the block always starts with "  <pkg>:" (stable anchor)
    out.append("  %s:" % pkg)
    out.append("    kind: lib-assembled")
    out.append("    subdir: %s" % pkg)
    out.append("    extract_paths:")
    out.append("    - %s" % pkg)
    out.append("    binaries: []")
    out.append("    include_subdirs:")
    for s in subs:
        out.append("    - %s" % s)
    out.append("    lib_subdirs:")
    out.append("    - lib")
    out.append("    libs:")
    for l in asm_libs:
        out.append("    - %s" % l)
    out.append("    virtual_files:")
    for v in P.get("assembly_virtual_files", ["lib/lib%s.a" % P["contract_lib"]]):
        out.append("    - %s" % v)
    out.append("    assembles:")
    for name in P["assembly"]:
        out.append("    - ports/gcc--gnu/%s-%s" % (pkg, name))
    for name, _desc, _deps, tus in P["units"]:
        out.append("  %s-%s:" % (pkg, name))
        out.append("    kind: lib")
        out.append("    subdir: %s" % pkg)
        out.append("    extract_paths:")
        for t in tus:
            out.append("    - %s/%s" % (pkg, t))
        for h in P["headers"]:
            out.append("    - %s" % h)
        out.append("    binaries: []")
        if P.get("cspec_defines"):
            out.append("    defines:")
            for d in P["cspec_defines"]:
                out.append("    - %s" % d)
        out.append("    include_subdirs:")
        for s in subs:
            out.append("    - %s" % s)
        out.append("    lib_subdirs:")
        out.append("    - lib")
        out.append("    libs:")
        out.append("    - %s-%s" % (P["contract_lib"], name))
        out.append("    virtual_files:")
        out.append("    - lib/lib%s-%s.a" % (P["contract_lib"], name))
    for name, _desc, tus in P.get("data_units", []):
        out.append("  %s-%s:" % (pkg, name))
        out.append("    kind: data")
        out.append("    subdir: %s" % pkg)
        out.append("    extract_paths:")
        for t in tus:
            out.append("    - %s/%s" % (pkg, t))
        for h in P["headers"]:
            out.append("    - %s" % h)
        out.append("    binaries: []")
        out.append("    include_subdirs: []")
        out.append("    lib_subdirs: []")
        out.append("    libs: []")
        out.append("    virtual_files: []")
    return "\n".join(out) + "\n"


def emit_component_build_entries(pkg):
    P = PACKAGES[pkg]
    out = []
    out.append("  %s:" % pkg)
    out.append('    manifest: "%s"' % yaml_escape(P["manifest_note"]))
    out.append("    sources: []   # the assembly compiles nothing; members live in component_build.%s-<unit>" % pkg)
    for name, _desc, _deps, tus in P["units"]:
        out.append("  %s-%s:" % (pkg, name))
        out.append("    sources:")
        for t in tus:
            out.append("    - %s" % t)
    for name, _desc, tus in P.get("data_units", []):
        out.append("  %s-%s:" % (pkg, name))
        out.append("    sources:")
        for t in tus:
            out.append("    - %s" % t)
    return "\n".join(out) + "\n"


def emit_unit_features(pkg, name, desc, deps):
    P = PACKAGES[pkg]
    cons = ['      - "ports/gcc--gnu/config"']
    for d in deps:
        cons.append('      - "ports/gcc--gnu/%s-%s"' % (pkg, d))
    for d in P.get("external", {}).get(name, []):
        if "/" in d:
            cons.append('      - "%s"' % d)   # whole-port edge (boundary units, e.g. libiberty assembly)
        else:
            cons.append('      - "ports/gcc--gnu/%s-%s"' % (P["external_family"], d))
    return """\
schema: 2
port: ports/gcc--gnu/%(pkg)s-%(name)s
version: "16.2.0"
version_range: "10.0.0..19.99.99"
license: "GPL-3.0-or-later WITH GCC-exception-3.1"
description: "GNU GCC 16.2.0 functional atom: %(pkg)s %(desc)s"
abi_surface: c
compat_ring: 0
default_mode: source
modes:
  source:
    scope: store
    portable: true
    mutates_host: false
    source:
      url: "%(url)s"
      sha256: "%(sha)s"
    build_dependencies:
      - "plugins/systems/cc[bootstrap]"
      - "plugins/acquire/http-tar"
      - "plugins/toolchain/c-toolchain"
      - "plugins/recipe"
    consume_dependencies:
%(cons)s
    runtime_dependencies: []
features: {}
""" % {"pkg": pkg, "name": name, "desc": yaml_escape(desc), "url": GCC_URL, "sha": GCC_SHA,
       "cons": "\n".join(cons)}


def emit_assembly_features(pkg):
    P = PACKAGES[pkg]
    cons = ['      - "ports/gcc--gnu/config"']
    for name in P["assembly"]:
        cons.append('      - "ports/gcc--gnu/%s-%s"' % (pkg, name))
    ext = set()
    for v in P.get("external", {}).values():
        ext.update(v)
    for d in sorted(ext):
        if "/" in d:
            cons.append('      - "%s"' % d)   # whole-port edge (boundary units)
        else:
            cons.append('      - "ports/gcc--gnu/%s-%s"' % (P["external_family"], d))
    return """\
schema: 2
port: ports/gcc--gnu/%(pkg)s
version: "16.2.0"
version_range: "10.0.0..19.99.99"
license: "GPL-3.0-or-later WITH GCC-exception-3.1"
description: "GNU GCC 16.2.0 functional atom: %(pkg)s thin assembly (lib%(lib)s.a over the default-variant unit atoms)"
abi_surface: c
compat_ring: 0
default_mode: source
modes:
  source:
    scope: store
    portable: true
    mutates_host: false
    source:
      url: "%(url)s"
      sha256: "%(sha)s"
    build_dependencies:
      - "plugins/systems/cc[bootstrap]"
      - "plugins/acquire/http-tar"
      - "plugins/toolchain/c-toolchain"
      - "plugins/recipe"
    consume_dependencies:
%(cons)s
    runtime_dependencies: []
features: {}
""" % {"pkg": pkg, "lib": P["contract_lib"], "url": GCC_URL, "sha": GCC_SHA,
       "cons": "\n".join(cons)}


def emit_data_features(pkg, name, desc):
    return """\
schema: 2
port: ports/gcc--gnu/%(pkg)s-%(name)s
version: "16.2.0"
version_range: "10.0.0..19.99.99"
license: "GPL-3.0-or-later WITH GCC-exception-3.1"
description: "GNU GCC 16.2.0 functional atom: %(pkg)s %(desc)s"
abi_surface: tool
compat_ring: 0
exports_link_artifacts: false
default_mode: source
modes:
  source:
    scope: store
    portable: true
    mutates_host: false
    source:
      url: "%(url)s"
      sha256: "%(sha)s"
    build_dependencies:
      - "plugins/systems/cc[bootstrap]"
      - "plugins/acquire/http-tar"
      - "plugins/toolchain/c-toolchain"
      - "plugins/recipe"
    consume_dependencies: []
    runtime_dependencies: []
features: {}
""" % {"pkg": pkg, "name": name, "desc": yaml_escape(desc), "url": GCC_URL, "sha": GCC_SHA}


BUILD_LUA = "return load_local(\"../_common.lua\").component()\n"

USE_LUA = """\
-- Active dual-contract use.lua (consume=dev/build, activate=runtime only; ZERO static values!)
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        util.prepend(env, "CPATH", m.includes)
        util.prepend(env, "LIBRARY_PATH", m.libdirs)
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        if m.linkage == "shared" or m.scope == "system" then
            local key = "LD_LIBRARY_PATH"
            util.prepend(env, key, m.libdirs)
        end
    end,
}
"""


def replace_between(text, start, end, repl):
    i = text.index(start)
    j = text.index(end, i) if end else len(text)
    return text[:i] + repl + text[j:]


def upsert_component_build(pm_text, pkg, entries):
    """Insert/refresh this package's component_build entries without clobbering others."""
    lines = pm_text.split("\n")
    try:
        cb = lines.index("component_build:")
    except ValueError:
        return pm_text + "component_build:\n" + entries
    # drop existing entries of this package (idempotent regen)
    out = lines[: cb + 1]
    skip = False
    for ln in lines[cb + 1:]:
        if ln.startswith("  ") and ln.endswith(":") and not ln.startswith("    "):
            key = ln.strip()[:-1]
            skip = (key == pkg or key.startswith(pkg + "-"))
        if not skip:
            out.append(ln)
    while out and out[-1] == "":
        out.pop()
    return "\n".join(out) + "\n" + entries


def emit():
    for pkg in PACKAGES:
        P = PACKAGES[pkg]
        facts = open(FACTS).read()
        # package block sits between its own key and the next known sibling key
        nxt = {"libcpp": "  libdecnumber:", "libdecnumber": "  libcody:", "libcody": "  libcc1:",
               "libcc1": "  lto-plugin:", "libssp": "  libvtv:", "libvtv": "  sanitizer-common:",
               "libobjc": "  libssp:", "libatomic": "  libquadmath:", "libitm": "  libobjc:"}[pkg]
        facts = replace_between(facts, "  %s:\n" % pkg, nxt, emit_facts_block(pkg))
        open(FACTS, "w").write(facts)

        pm = open(PMACROS).read()
        pm = upsert_component_build(pm, pkg, emit_component_build_entries(pkg))
        open(PMACROS, "w").write(pm)

        for name, desc, deps, _tus in P["units"]:
            d = os.path.join(FAMILY, "%s-%s" % (pkg, name))
            os.makedirs(d, exist_ok=True)
            open(os.path.join(d, "build.lua"), "w").write(BUILD_LUA)
            open(os.path.join(d, "features.yaml"), "w").write(emit_unit_features(pkg, name, desc, deps))
            open(os.path.join(d, "use.lua"), "w").write(USE_LUA)

        for name, desc, _tus in P.get("data_units", []):
            d = os.path.join(FAMILY, "%s-%s" % (pkg, name))
            os.makedirs(d, exist_ok=True)
            open(os.path.join(d, "build.lua"), "w").write(BUILD_LUA)
            open(os.path.join(d, "features.yaml"), "w").write(emit_data_features(pkg, name, desc))
            open(os.path.join(d, "use.lua"), "w").write(USE_LUA)

        d = os.path.join(FAMILY, pkg)
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, "build.lua"), "w").write(BUILD_LUA)
        open(os.path.join(d, "features.yaml"), "w").write(emit_assembly_features(pkg))
        open(os.path.join(d, "use.lua"), "w").write(USE_LUA)
        print("emitted %s: %d unit atoms + %d data + assembly -> %s"
              % (pkg, len(P["units"]), len(P.get("data_units", [])), FAMILY))


def audit():
    ok = True
    for pkg, P in PACKAGES.items():
        claimed = []
        for name, _d, _deps, tus in P["units"]:
            claimed.extend(tus)
        for name, _d, tus in P.get("data_units", []):
            claimed.extend(tus)
        dup = sorted({t for t in claimed if claimed.count(t) > 1})
        missing = sorted(set(P["manifest"]) - set(claimed))
        extra = sorted(set(claimed) - set(P["manifest"]))
        if dup:
            print("FAIL %s multi-claim: %s" % (pkg, dup))
            ok = False
        if missing:
            print("FAIL %s unclaimed manifest TUs: %s" % (pkg, missing))
            ok = False
        if extra:
            print("FAIL %s claimed non-manifest TUs: %s" % (pkg, extra))
            ok = False
        names = {n for n, _, _, _ in P["units"]}
        table = {n: set(deps) for n, _d, deps, _t in P["units"]}
        for caller, callees in P["edges"].items():
            if table.get(caller) != callees:
                print("FAIL %s edge mismatch %s: declared %s oracle %s"
                      % (pkg, caller, sorted(table.get(caller, [])), sorted(callees)))
                ok = False
        for caller, callees in table.items():
            for c in callees:
                if c not in names:
                    print("FAIL %s unknown dep: %s -> %s" % (pkg, caller, c))
                    ok = False
        for name, _, _, _ in P["units"]:
            for fn in ("build.lua", "features.yaml", "use.lua"):
                if not os.path.isfile(os.path.join(FAMILY, "%s-%s" % (pkg, name), fn)):
                    print("FAIL %s missing port file: %s-%s/%s" % (pkg, pkg, name, fn))
                    ok = False
        for name, _, _ in P.get("data_units", []):
            for fn in ("build.lua", "features.yaml", "use.lua"):
                if not os.path.isfile(os.path.join(FAMILY, "%s-%s" % (pkg, name), fn)):
                    print("FAIL %s missing port file: %s-%s/%s" % (pkg, pkg, name, fn))
                    ok = False
        for name in P["assembly"]:
            if name not in names:
                print("FAIL %s assembly member not a unit: %s" % (pkg, name))
                ok = False
        if ok:
            print("%s OK: %d manifest TUs -> %d atoms, %d oracle edges exact, 0 unclaimed 0 multi-claim"
                  % (pkg, len(P["manifest"]), len(P["units"]), len(P["edges"])))
    return 0 if ok else 1


if __name__ == "__main__":
    if "--audit" in sys.argv:
        sys.exit(audit())
    emit()
    sys.exit(audit())
