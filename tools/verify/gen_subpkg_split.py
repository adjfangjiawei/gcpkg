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


# --------------------------------------------------------------------- libquadmath
# Oracle = Makefile.am real construction: single libquadmath.la, 114 TUs =
# math/*.c (95) + printf/*.c (16) + strtod/*.c (3, strtod_l.c is an #include
# template, not a TU). AM_CPPFLAGS=-I ../include; config.h shim needs
# STDC_HEADERS + USE_LOCALECONV (NOT USE_NL_LANGINFO / USE_I18N_NUMBER_H - the
# #ifdef langinfo/i18n paths need extra machinery). -std=gnu11, __float128.
# nm-frozen edges (73/114 TUs have intra edges): fabsq (fan-in 38), copysignq
# (20), isinfq/nanq (14) are the leaf helpers; printf/ mpn cluster (add_n cmp
# mul mul_1 mul_n sub_n submul_1 divrem) also serves strtoflt128 (cross-dir
# edges); remaining undefineds = libc errno + libgcc __*tf3 soft-fp builtins
# (TFmode quad-precision, libgcc atomization comes later in this battle).
QUAD_MANIFEST = [
    "math/x2y2m1q.c",
    "math/acoshq.c",
    "math/fmodq.c",
    "math/acosq.c",
    "math/frexpq.c",
    "math/rem_pio2q.c",
    "math/asinhq.c",
    "math/hypotq.c",
    "math/remainderq.c",
    "math/asinq.c",
    "math/rintq.c",
    "math/atan2q.c",
    "math/isinfq.c",
    "math/roundq.c",
    "math/atanhq.c",
    "math/isnanq.c",
    "math/scalblnq.c",
    "math/atanq.c",
    "math/j0q.c",
    "math/scalbnq.c",
    "math/cbrtq.c",
    "math/j1q.c",
    "math/signbitq.c",
    "math/ceilq.c",
    "math/jnq.c",
    "math/sincos_table.c",
    "math/complex.c",
    "math/ldexpq.c",
    "math/sincosq.c",
    "math/copysignq.c",
    "math/lgammaq.c",
    "math/sincosq_kernel.c",
    "math/coshq.c",
    "math/llroundq.c",
    "math/sinhq.c",
    "math/cosq.c",
    "math/log10q.c",
    "math/sinq.c",
    "math/cosq_kernel.c",
    "math/log1pq.c",
    "math/sinq_kernel.c",
    "math/erfq.c",
    "math/logq.c",
    "math/sqrtq.c",
    "math/expm1q.c",
    "math/lroundq.c",
    "math/tanhq.c",
    "math/expq.c",
    "math/modfq.c",
    "math/tanq.c",
    "math/fabsq.c",
    "math/nanq.c",
    "math/tgammaq.c",
    "math/finiteq.c",
    "math/nextafterq.c",
    "math/truncq.c",
    "math/floorq.c",
    "math/powq.c",
    "math/fmaq.c",
    "math/logbq.c",
    "math/exp2q.c",
    "math/issignalingq.c",
    "math/lgammaq_neg.c",
    "math/lgammaq_product.c",
    "math/tanq_kernel.c",
    "math/tgammaq_product.c",
    "math/casinhq_kernel.c",
    "math/cacoshq.c",
    "math/cacosq.c",
    "math/casinhq.c",
    "math/casinq.c",
    "math/catanhq.c",
    "math/catanq.c",
    "math/cimagq.c",
    "math/conjq.c",
    "math/cprojq.c",
    "math/crealq.c",
    "math/fdimq.c",
    "math/fmaxq.c",
    "math/fminq.c",
    "math/ilogbq.c",
    "math/llrintq.c",
    "math/log2q.c",
    "math/lrintq.c",
    "math/nearbyintq.c",
    "math/remquoq.c",
    "math/ccoshq.c",
    "math/cexpq.c",
    "math/clog10q.c",
    "math/clogq.c",
    "math/csinq.c",
    "math/csinhq.c",
    "math/csqrtq.c",
    "math/ctanq.c",
    "math/ctanhq.c",
    "printf/addmul_1.c",
    "printf/add_n.c",
    "printf/cmp.c",
    "printf/divrem.c",
    "printf/flt1282mpn.c",
    "printf/fpioconst.c",
    "printf/lshift.c",
    "printf/mul_1.c",
    "printf/mul_n.c",
    "printf/mul.c",
    "printf/printf_fphex.c",
    "printf/printf_fp.c",
    "printf/quadmath-printf.c",
    "printf/rshift.c",
    "printf/submul_1.c",
    "printf/sub_n.c",
    "strtod/strtoflt128.c",
    "strtod/mpn2flt128.c",
    "strtod/tens_in_limb.c",
]

QUAD_UNITS = [
    ("x2y2m1q", "quadmath x2y2m1q (math)", ['fabsq', 'fmaq'], ["math/x2y2m1q.c"]),
    ("acoshq", "quadmath acoshq (math)", ['log1pq', 'logq', 'sqrtq'], ["math/acoshq.c"]),
    ("fmodq", "quadmath fmodq (math)", [], ["math/fmodq.c"]),
    ("acosq", "quadmath acosq (math)", ['sqrtq'], ["math/acosq.c"]),
    ("frexpq", "quadmath frexpq (math)", [], ["math/frexpq.c"]),
    ("rem_pio2q", "quadmath rem_pio2q (math)", [], ["math/rem_pio2q.c"]),
    ("asinhq", "quadmath asinhq (math)", ['fabsq', 'log1pq', 'logq', 'sqrtq'], ["math/asinhq.c"]),
    ("hypotq", "quadmath hypotq (math)", ['issignalingq', 'sqrtq'], ["math/hypotq.c"]),
    ("remainderq", "quadmath remainderq (math)", ['fabsq', 'fmodq'], ["math/remainderq.c"]),
    ("asinq", "quadmath asinq (math)", ['fabsq', 'sqrtq'], ["math/asinq.c"]),
    ("rintq", "quadmath rintq (math)", [], ["math/rintq.c"]),
    ("atan2q", "quadmath atan2q (math)", ['atanq', 'fabsq'], ["math/atan2q.c"]),
    ("isinfq", "quadmath isinfq (math)", [], ["math/isinfq.c"]),
    ("roundq", "quadmath roundq (math)", [], ["math/roundq.c"]),
    ("atanhq", "quadmath atanhq (math)", ['fabsq', 'log1pq'], ["math/atanhq.c"]),
    ("isnanq", "quadmath isnanq (math)", [], ["math/isnanq.c"]),
    ("scalblnq", "quadmath scalblnq (math)", ['copysignq'], ["math/scalblnq.c"]),
    ("atanq", "quadmath atanq (math)", ['fabsq'], ["math/atanq.c"]),
    ("j0q", "quadmath j0q (math)", ['cosq', 'fabsq', 'finiteq', 'logq', 'sincosq', 'sqrtq'], ["math/j0q.c"]),
    ("scalbnq", "quadmath scalbnq (math)", ['copysignq'], ["math/scalbnq.c"]),
    ("cbrtq", "quadmath cbrtq (math)", ['finiteq', 'frexpq', 'ldexpq'], ["math/cbrtq.c"]),
    ("j1q", "quadmath j1q (math)", ['cosq', 'fabsq', 'finiteq', 'isinfq', 'logq', 'sincosq', 'sqrtq'], ["math/j1q.c"]),
    ("signbitq", "quadmath signbitq (math)", [], ["math/signbitq.c"]),
    ("ceilq", "quadmath ceilq (math)", [], ["math/ceilq.c"]),
    ("jnq", "quadmath jnq (math)", ['copysignq', 'fabsq', 'finiteq', 'isinfq', 'j0q', 'j1q', 'logq', 'sincosq', 'sqrtq'], ["math/jnq.c"]),
    ("sincos_table", "quadmath sincos_table (math)", [], ["math/sincos_table.c"]),
    ("complex", "quadmath complex (math)", ['atan2q', 'ccoshq', 'cexpq', 'clogq', 'hypotq', 'sincosq'], ["math/complex.c"]),
    ("ldexpq", "quadmath ldexpq (math)", ['finiteq', 'scalbnq'], ["math/ldexpq.c"]),
    ("sincosq", "quadmath sincosq (math)", ['isinfq', 'rem_pio2q', 'sincosq_kernel'], ["math/sincosq.c"]),
    ("copysignq", "quadmath copysignq (math)", [], ["math/copysignq.c"]),
    ("lgammaq", "quadmath lgammaq (math)", ['fabsq', 'finiteq', 'floorq', 'lgammaq_neg', 'logq', 'signbitq', 'sinq'], ["math/lgammaq.c"]),
    ("sincosq_kernel", "quadmath sincosq_kernel (math)", ['fabsq', 'signbitq', 'sincos_table'], ["math/sincosq_kernel.c"]),
    ("coshq", "quadmath coshq (math)", ['expm1q', 'expq'], ["math/coshq.c"]),
    ("llroundq", "quadmath llroundq (math)", [], ["math/llroundq.c"]),
    ("sinhq", "quadmath sinhq (math)", ['expm1q', 'expq', 'fabsq'], ["math/sinhq.c"]),
    ("cosq", "quadmath cosq (math)", ['cosq_kernel', 'rem_pio2q', 'sinq_kernel'], ["math/cosq.c"]),
    ("log10q", "quadmath log10q (math)", ['fabsq', 'frexpq'], ["math/log10q.c"]),
    ("sinq", "quadmath sinq (math)", ['cosq_kernel', 'rem_pio2q', 'sinq_kernel'], ["math/sinq.c"]),
    ("cosq_kernel", "quadmath cosq_kernel (math)", ['signbitq', 'sincos_table'], ["math/cosq_kernel.c"]),
    ("log1pq", "quadmath log1pq (math)", ['fabsq', 'frexpq'], ["math/log1pq.c"]),
    ("sinq_kernel", "quadmath sinq_kernel (math)", ['fabsq', 'sincos_table'], ["math/sinq_kernel.c"]),
    ("erfq", "quadmath erfq (math)", ['expq', 'fabsq'], ["math/erfq.c"]),
    ("logq", "quadmath logq (math)", ['frexpq'], ["math/logq.c"]),
    ("sqrtq", "quadmath sqrtq (math)", ['frexpq', 'isinfq', 'isnanq', 'scalbnq'], ["math/sqrtq.c"]),
    ("expm1q", "quadmath expm1q (math)", ['expq', 'fabsq', 'floorq', 'ldexpq'], ["math/expm1q.c"]),
    ("lroundq", "quadmath lroundq (math)", [], ["math/lroundq.c"]),
    ("tanhq", "quadmath tanhq (math)", ['expm1q', 'fabsq'], ["math/tanhq.c"]),
    ("expq", "quadmath expq (math)", ['isinfq'], ["math/expq.c"]),
    ("modfq", "quadmath modfq (math)", [], ["math/modfq.c"]),
    ("tanq", "quadmath tanq (math)", ['rem_pio2q', 'tanq_kernel'], ["math/tanq.c"]),
    ("fabsq", "quadmath fabsq (math)", [], ["math/fabsq.c"]),
    ("nanq", "quadmath nanq (math)", [], ["math/nanq.c"]),
    ("tgammaq", "quadmath tgammaq (math)", ['ceilq', 'copysignq', 'cosq', 'exp2q', 'expm1q', 'expq', 'frexpq', 'isinfq', 'lgammaq', 'logq', 'powq', 'rintq', 'roundq', 'scalbnq', 'sinq', 'sqrtq', 'tgammaq_product', 'truncq'], ["math/tgammaq.c"]),
    ("finiteq", "quadmath finiteq (math)", [], ["math/finiteq.c"]),
    ("nextafterq", "quadmath nextafterq (math)", [], ["math/nextafterq.c"]),
    ("truncq", "quadmath truncq (math)", [], ["math/truncq.c"]),
    ("floorq", "quadmath floorq (math)", [], ["math/floorq.c"]),
    ("powq", "quadmath powq (math)", ['fabsq', 'floorq', 'issignalingq', 'scalbnq', 'sqrtq'], ["math/powq.c"]),
    ("fmaq", "quadmath fmaq (math)", [], ["math/fmaq.c"]),
    ("logbq", "quadmath logbq (math)", ['fabsq'], ["math/logbq.c"]),
    ("exp2q", "quadmath exp2q (math)", ['expq', 'fabsq', 'isinfq', 'scalbnq'], ["math/exp2q.c"]),
    ("issignalingq", "quadmath issignalingq (math)", [], ["math/issignalingq.c"]),
    ("lgammaq_neg", "quadmath lgammaq_neg (math)", ['cosq', 'fabsq', 'floorq', 'lgammaq_product', 'log1pq', 'logq', 'sinq'], ["math/lgammaq_neg.c"]),
    ("lgammaq_product", "quadmath lgammaq_product (math)", ['fmaq'], ["math/lgammaq_product.c"]),
    ("tanq_kernel", "quadmath tanq_kernel (math)", ['fabsq'], ["math/tanq_kernel.c"]),
    ("tgammaq_product", "quadmath tgammaq_product (math)", ['fmaq'], ["math/tgammaq_product.c"]),
    ("casinhq_kernel", "quadmath casinhq_kernel (math)", ['atan2q', 'clogq', 'copysignq', 'csqrtq', 'fabsq', 'hypotq', 'log1pq', 'logq', 'sqrtq'], ["math/casinhq_kernel.c"]),
    ("cacoshq", "quadmath cacoshq (math)", ['casinhq_kernel', 'copysignq', 'nanq', 'signbitq'], ["math/cacoshq.c"]),
    ("cacosq", "quadmath cacosq (math)", ['casinhq_kernel', 'casinq'], ["math/cacosq.c"]),
    ("casinhq", "quadmath casinhq (math)", ['casinhq_kernel', 'copysignq', 'nanq'], ["math/casinhq.c"]),
    ("casinq", "quadmath casinq (math)", ['casinhq', 'copysignq', 'isinfq', 'isnanq', 'nanq'], ["math/casinq.c"]),
    ("catanhq", "quadmath catanhq (math)", ['atan2q', 'copysignq', 'fabsq', 'hypotq', 'log1pq', 'logq', 'nanq', 'x2y2m1q'], ["math/catanhq.c"]),
    ("catanq", "quadmath catanq (math)", ['atan2q', 'copysignq', 'fabsq', 'hypotq', 'log1pq', 'logq', 'nanq', 'x2y2m1q'], ["math/catanq.c"]),
    ("cimagq", "quadmath cimagq (math)", [], ["math/cimagq.c"]),
    ("conjq", "quadmath conjq (math)", [], ["math/conjq.c"]),
    ("cprojq", "quadmath cprojq (math)", ['copysignq', 'isinfq'], ["math/cprojq.c"]),
    ("crealq", "quadmath crealq (math)", [], ["math/crealq.c"]),
    ("fdimq", "quadmath fdimq (math)", ['isinfq'], ["math/fdimq.c"]),
    ("fmaxq", "quadmath fmaxq (math)", ['isnanq', 'issignalingq'], ["math/fmaxq.c"]),
    ("fminq", "quadmath fminq (math)", ['isnanq', 'issignalingq'], ["math/fminq.c"]),
    ("ilogbq", "quadmath ilogbq (math)", [], ["math/ilogbq.c"]),
    ("llrintq", "quadmath llrintq (math)", [], ["math/llrintq.c"]),
    ("log2q", "quadmath log2q (math)", ['fabsq', 'frexpq'], ["math/log2q.c"]),
    ("lrintq", "quadmath lrintq (math)", [], ["math/lrintq.c"]),
    ("nearbyintq", "quadmath nearbyintq (math)", [], ["math/nearbyintq.c"]),
    ("remquoq", "quadmath remquoq (math)", ['fabsq', 'fmodq'], ["math/remquoq.c"]),
    ("ccoshq", "quadmath ccoshq (math)", ['copysignq', 'coshq', 'expq', 'fabsq', 'nanq', 'signbitq', 'sincosq', 'sinhq'], ["math/ccoshq.c"]),
    ("cexpq", "quadmath cexpq (math)", ['copysignq', 'expq', 'fabsq', 'nanq', 'signbitq', 'sincosq'], ["math/cexpq.c"]),
    ("clog10q", "quadmath clog10q (math)", ['atan2q', 'copysignq', 'fabsq', 'hypotq', 'log10q', 'log1pq', 'nanq', 'scalbnq', 'signbitq', 'x2y2m1q'], ["math/clog10q.c"]),
    ("clogq", "quadmath clogq (math)", ['atan2q', 'copysignq', 'fabsq', 'hypotq', 'log1pq', 'logq', 'nanq', 'scalbnq', 'signbitq', 'x2y2m1q'], ["math/clogq.c"]),
    ("csinq", "quadmath csinq (math)", ['copysignq', 'coshq', 'expq', 'fabsq', 'nanq', 'signbitq', 'sincosq', 'sinhq'], ["math/csinq.c"]),
    ("csinhq", "quadmath csinhq (math)", ['copysignq', 'coshq', 'expq', 'fabsq', 'nanq', 'signbitq', 'sincosq', 'sinhq'], ["math/csinhq.c"]),
    ("csqrtq", "quadmath csqrtq (math)", ['copysignq', 'fabsq', 'hypotq', 'nanq', 'scalbnq', 'sqrtq'], ["math/csqrtq.c"]),
    ("ctanq", "quadmath ctanq (math)", ['copysignq', 'coshq', 'expq', 'fabsq', 'finiteq', 'isinfq', 'nanq', 'sincosq', 'sinhq'], ["math/ctanq.c"]),
    ("ctanhq", "quadmath ctanhq (math)", ['copysignq', 'coshq', 'expq', 'fabsq', 'finiteq', 'isinfq', 'nanq', 'sincosq', 'sinhq'], ["math/ctanhq.c"]),
    ("addmul_1", "quadmath addmul_1 (printf)", [], ["printf/addmul_1.c"]),
    ("add_n", "quadmath add_n (printf)", [], ["printf/add_n.c"]),
    ("cmp", "quadmath cmp (printf)", [], ["printf/cmp.c"]),
    ("divrem", "quadmath divrem (printf)", ['add_n', 'cmp', 'sub_n', 'submul_1'], ["printf/divrem.c"]),
    ("flt1282mpn", "quadmath flt1282mpn (printf)", [], ["printf/flt1282mpn.c"]),
    ("fpioconst", "quadmath fpioconst (printf)", [], ["printf/fpioconst.c"]),
    ("lshift", "quadmath lshift (printf)", [], ["printf/lshift.c"]),
    ("mul_1", "quadmath mul_1 (printf)", [], ["printf/mul_1.c"]),
    ("mul_n", "quadmath mul_n (printf)", ['add_n', 'addmul_1', 'cmp', 'mul_1', 'sub_n'], ["printf/mul_n.c"]),
    ("mul", "quadmath mul (printf)", ['add_n', 'addmul_1', 'mul_1', 'mul_n'], ["printf/mul.c"]),
    ("printf_fphex", "quadmath printf_fphex (printf)", ['isinfq', 'isnanq', 'quadmath-printf', 'signbitq'], ["printf/printf_fphex.c"]),
    ("printf_fp", "quadmath printf_fp (printf)", ['cmp', 'divrem', 'flt1282mpn', 'fpioconst', 'isinfq', 'isnanq', 'lshift', 'mul', 'mul_1', 'quadmath-printf', 'rshift'], ["printf/printf_fp.c"]),
    ("quadmath-printf", "quadmath quadmath-printf (printf)", ['printf_fp', 'printf_fphex'], ["printf/quadmath-printf.c"]),
    ("rshift", "quadmath rshift (printf)", [], ["printf/rshift.c"]),
    ("submul_1", "quadmath submul_1 (printf)", [], ["printf/submul_1.c"]),
    ("sub_n", "quadmath sub_n (printf)", [], ["printf/sub_n.c"]),
    ("strtoflt128", "quadmath strtoflt128 (strtod)", ['add_n', 'cmp', 'fpioconst', 'lshift', 'mpn2flt128', 'mul', 'mul_1', 'rshift', 'submul_1', 'tens_in_limb'], ["strtod/strtoflt128.c"]),
    ("mpn2flt128", "quadmath mpn2flt128 (strtod)", [], ["strtod/mpn2flt128.c"]),
    ("tens_in_limb", "quadmath tens_in_limb (strtod)", [], ["strtod/tens_in_limb.c"]),
]

QUAD_EDGES = {
    "acoshq": {"log1pq", "logq", "sqrtq"},
    "acosq": {"sqrtq"},
    "asinhq": {"fabsq", "log1pq", "logq", "sqrtq"},
    "asinq": {"fabsq", "sqrtq"},
    "atan2q": {"atanq", "fabsq"},
    "atanhq": {"fabsq", "log1pq"},
    "atanq": {"fabsq"},
    "cacoshq": {"casinhq_kernel", "copysignq", "nanq", "signbitq"},
    "cacosq": {"casinhq_kernel", "casinq"},
    "casinhq": {"casinhq_kernel", "copysignq", "nanq"},
    "casinhq_kernel": {"atan2q", "clogq", "copysignq", "csqrtq", "fabsq", "hypotq", "log1pq", "logq", "sqrtq"},
    "casinq": {"casinhq", "copysignq", "isinfq", "isnanq", "nanq"},
    "catanhq": {"atan2q", "copysignq", "fabsq", "hypotq", "log1pq", "logq", "nanq", "x2y2m1q"},
    "catanq": {"atan2q", "copysignq", "fabsq", "hypotq", "log1pq", "logq", "nanq", "x2y2m1q"},
    "cbrtq": {"finiteq", "frexpq", "ldexpq"},
    "ccoshq": {"copysignq", "coshq", "expq", "fabsq", "nanq", "signbitq", "sincosq", "sinhq"},
    "cexpq": {"copysignq", "expq", "fabsq", "nanq", "signbitq", "sincosq"},
    "clog10q": {"atan2q", "copysignq", "fabsq", "hypotq", "log10q", "log1pq", "nanq", "scalbnq", "signbitq", "x2y2m1q"},
    "clogq": {"atan2q", "copysignq", "fabsq", "hypotq", "log1pq", "logq", "nanq", "scalbnq", "signbitq", "x2y2m1q"},
    "complex": {"atan2q", "ccoshq", "cexpq", "clogq", "hypotq", "sincosq"},
    "coshq": {"expm1q", "expq"},
    "cosq": {"cosq_kernel", "rem_pio2q", "sinq_kernel"},
    "cosq_kernel": {"signbitq", "sincos_table"},
    "cprojq": {"copysignq", "isinfq"},
    "csinhq": {"copysignq", "coshq", "expq", "fabsq", "nanq", "signbitq", "sincosq", "sinhq"},
    "csinq": {"copysignq", "coshq", "expq", "fabsq", "nanq", "signbitq", "sincosq", "sinhq"},
    "csqrtq": {"copysignq", "fabsq", "hypotq", "nanq", "scalbnq", "sqrtq"},
    "ctanhq": {"copysignq", "coshq", "expq", "fabsq", "finiteq", "isinfq", "nanq", "sincosq", "sinhq"},
    "ctanq": {"copysignq", "coshq", "expq", "fabsq", "finiteq", "isinfq", "nanq", "sincosq", "sinhq"},
    "divrem": {"add_n", "cmp", "sub_n", "submul_1"},
    "erfq": {"expq", "fabsq"},
    "exp2q": {"expq", "fabsq", "isinfq", "scalbnq"},
    "expm1q": {"expq", "fabsq", "floorq", "ldexpq"},
    "expq": {"isinfq"},
    "fdimq": {"isinfq"},
    "fmaxq": {"isnanq", "issignalingq"},
    "fminq": {"isnanq", "issignalingq"},
    "hypotq": {"issignalingq", "sqrtq"},
    "j0q": {"cosq", "fabsq", "finiteq", "logq", "sincosq", "sqrtq"},
    "j1q": {"cosq", "fabsq", "finiteq", "isinfq", "logq", "sincosq", "sqrtq"},
    "jnq": {"copysignq", "fabsq", "finiteq", "isinfq", "j0q", "j1q", "logq", "sincosq", "sqrtq"},
    "ldexpq": {"finiteq", "scalbnq"},
    "lgammaq": {"fabsq", "finiteq", "floorq", "lgammaq_neg", "logq", "signbitq", "sinq"},
    "lgammaq_neg": {"cosq", "fabsq", "floorq", "lgammaq_product", "log1pq", "logq", "sinq"},
    "lgammaq_product": {"fmaq"},
    "log10q": {"fabsq", "frexpq"},
    "log1pq": {"fabsq", "frexpq"},
    "log2q": {"fabsq", "frexpq"},
    "logbq": {"fabsq"},
    "logq": {"frexpq"},
    "mul": {"add_n", "addmul_1", "mul_1", "mul_n"},
    "mul_n": {"add_n", "addmul_1", "cmp", "mul_1", "sub_n"},
    "powq": {"fabsq", "floorq", "issignalingq", "scalbnq", "sqrtq"},
    "printf_fp": {"cmp", "divrem", "flt1282mpn", "fpioconst", "isinfq", "isnanq", "lshift", "mul", "mul_1", "quadmath-printf", "rshift"},
    "printf_fphex": {"isinfq", "isnanq", "quadmath-printf", "signbitq"},
    "quadmath-printf": {"printf_fp", "printf_fphex"},
    "remainderq": {"fabsq", "fmodq"},
    "remquoq": {"fabsq", "fmodq"},
    "scalblnq": {"copysignq"},
    "scalbnq": {"copysignq"},
    "sincosq": {"isinfq", "rem_pio2q", "sincosq_kernel"},
    "sincosq_kernel": {"fabsq", "signbitq", "sincos_table"},
    "sinhq": {"expm1q", "expq", "fabsq"},
    "sinq": {"cosq_kernel", "rem_pio2q", "sinq_kernel"},
    "sinq_kernel": {"fabsq", "sincos_table"},
    "sqrtq": {"frexpq", "isinfq", "isnanq", "scalbnq"},
    "strtoflt128": {"add_n", "cmp", "fpioconst", "lshift", "mpn2flt128", "mul", "mul_1", "rshift", "submul_1", "tens_in_limb"},
    "tanhq": {"expm1q", "fabsq"},
    "tanq": {"rem_pio2q", "tanq_kernel"},
    "tanq_kernel": {"fabsq"},
    "tgammaq": {"ceilq", "copysignq", "cosq", "exp2q", "expm1q", "expq", "frexpq", "isinfq", "lgammaq", "logq", "powq", "rintq", "roundq", "scalbnq", "sinq", "sqrtq", "tgammaq_product", "truncq"},
    "tgammaq_product": {"fmaq"},
    "x2y2m1q": {"fabsq", "fmaq"},
}

QUAD_EXTERNAL = {}   # libc errno + libgcc __*tf3 soft-fp builtins (later)

QUAD_HEADERS = [
    "libquadmath/quadmath.h", "libquadmath/quadmath_weak.h", "libquadmath/quadmath-imp.h",
    "libquadmath/quadmath-rounding-mode.h", "libquadmath/sfp-machine.h",
    "libquadmath/quadmath.map", "libquadmath/strtod/strtod_l.c",
    "libquadmath/printf/_i18n_number.h", "libquadmath/printf/printf_fp.c",
]


# --------------------------------------------------------------------- libgomp
# Oracle = Makefile.am real construction (x86_64-linux, configure.tgt
# config_path = "linux/x86 linux posix" - accel/gcn/nvptx/mingw32 device
# configs out of scope): libgomp_la_SOURCES = 48 names resolved via vpath =
# 39 top-level .c + 8 config/linux/{lock,mutex,proc,sem,bar,ptrlock,affinity,
# allocator}.c (linux wins over top lock.c!) + 1 config/posix/time.c.
# taskloop.c is an #include template (task.c includes it); basic-allocator.c
# is device-config only (gcn/nvptx) - out of scope. USE_FORTRAN adds
# openacc.f90 (boundary: no gfortran in the oracle sandbox). plugin Makefrag
# adds nvptx/gcn plugin libs (device targets - out of scope).
# Build face: -I gccsrc/include (gomp-constants.h) + generated omp.h from
# omp.h.in (OMP_LOCK_SIZE=40/ALIGN=8, OMP_NEST_LOCK_SIZE=56/ALIGN=8 on
# x86_64-linux = public ABI sizes) + generated libgomp_f.h from libgomp_f.h.in
# (internal lock types from config/linux/omp-lock.h: int=4, {i,i,v*}=16,
# 25-locks 4/8) + config.h defines LIBGOMP_USE_PTHREADS, VERSION, OFFLOAD_PLUGINS.
# nm-frozen edges (44/48 have intra edges): hubs env(25) team(24) error(18)
# mutex(18) alloc(18); leaves time/oacc-target/target-indirect/target-cxa-dso-dtor.
GOMP_MANIFEST = [
    "alloc.c",
    "atomic.c",
    "barrier.c",
    "critical.c",
    "env.c",
    "error.c",
    "icv.c",
    "icv-device.c",
    "iter.c",
    "iter_ull.c",
    "loop.c",
    "loop_ull.c",
    "ordered.c",
    "parallel.c",
    "scope.c",
    "sections.c",
    "single.c",
    "task.c",
    "team.c",
    "work.c",
    "fortran.c",
    "target.c",
    "splay-tree.c",
    "libgomp-plugin.c",
    "oacc-parallel.c",
    "oacc-host.c",
    "oacc-init.c",
    "oacc-mem.c",
    "oacc-async.c",
    "oacc-plugin.c",
    "oacc-cuda.c",
    "priority_queue.c",
    "affinity-fmt.c",
    "teams.c",
    "simple-allocator.c",
    "oacc-profiling.c",
    "oacc-target.c",
    "target-indirect.c",
    "target-cxa-dso-dtor.c",
    "config/linux/lock.c",
    "config/linux/mutex.c",
    "config/linux/proc.c",
    "config/linux/sem.c",
    "config/linux/bar.c",
    "config/linux/ptrlock.c",
    "config/linux/affinity.c",
    "config/linux/allocator.c",
    "config/posix/time.c",
]

GOMP_UNITS = [
    ("alloc", "team memory allocator (alloc.c)", ['error'], ["alloc.c"]),
    ("atomic", "atomic operations (atomic.c)", ['mutex'], ["atomic.c"]),
    ("barrier", "barrier entry points (barrier.c)", ['bar', 'team'], ["barrier.c"]),
    ("critical", "critical section (critical.c)", ['mutex'], ["critical.c"]),
    ("env", "environment parsing (env.c)", ['affinity', 'affinity-fmt', 'alloc', 'allocator', 'error', 'oacc-init', 'oacc-profiling', 'proc', 'target', 'team'], ["env.c"]),
    ("error", "error handling (error.c)", ['env'], ["error.c"]),
    ("icv", "internal control variables (icv.c)", ['affinity', 'env', 'parallel', 'team'], ["icv.c"]),
    ("icv-device", "device ICVs (icv-device.c)", ['env', 'target', 'team'], ["icv-device.c"]),
    ("iter", "loop iteration helpers (iter.c)", ['team'], ["iter.c"]),
    ("iter_ull", "unsigned loop iterations (iter_ull.c)", ['team'], ["iter_ull.c"]),
    ("loop", "canonical loop runtime (loop.c)", ['alloc', 'env', 'iter', 'mutex', 'ordered', 'parallel', 'ptrlock', 'task', 'team', 'work'], ["loop.c"]),
    ("loop_ull", "unsigned loop runtime (loop_ull.c)", ['alloc', 'env', 'iter_ull', 'mutex', 'ordered', 'ptrlock', 'task', 'team', 'work'], ["loop_ull.c"]),
    ("ordered", "ordered construct (ordered.c)", ['alloc', 'sem', 'team'], ["ordered.c"]),
    ("parallel", "parallel construct (parallel.c)", ['bar', 'env', 'mutex', 'proc', 'task', 'team'], ["parallel.c"]),
    ("scope", "scope construct (scope.c)", ['ptrlock', 'task', 'team', 'work'], ["scope.c"]),
    ("sections", "sections construct (sections.c)", ['alloc', 'iter', 'parallel', 'ptrlock', 'task', 'team', 'work'], ["sections.c"]),
    ("single", "single construct (single.c)", ['bar', 'ptrlock', 'team', 'work'], ["single.c"]),
    ("task", "task runtime (task.c)", ['alloc', 'bar', 'env', 'error', 'mutex', 'priority_queue', 'sem', 'target', 'team'], ["task.c"]),
    ("team", "team construction (team.c)", ['affinity', 'affinity-fmt', 'alloc', 'bar', 'env', 'error', 'ptrlock', 'task', 'work'], ["team.c"]),
    ("work", "work-share runtime (work.c)", ['alloc', 'bar', 'ptrlock', 'team'], ["work.c"]),
    ("fortran", "Fortran ABI shims (fortran.c)", ['affinity', 'affinity-fmt', 'alloc', 'allocator', 'env', 'icv', 'icv-device', 'lock', 'parallel', 'proc', 'target', 'task', 'team', 'teams', 'time'], ["fortran.c"]),
    ("target", "target offload runtime (target.c)", ['alloc', 'env', 'error', 'icv-device', 'mutex', 'oacc-async', 'splay-tree', 'task', 'team'], ["target.c"]),
    ("splay-tree", "splay tree for target data (splay-tree.c)", ['error'], ["splay-tree.c"]),
    ("libgomp-plugin", "offload plugin loading (libgomp-plugin.c)", ['alloc', 'env', 'error', 'target'], ["libgomp-plugin.c"]),
    ("oacc-parallel", "OpenACC parallel (oacc-parallel.c)", ['env', 'error', 'mutex', 'oacc-async', 'oacc-init', 'oacc-mem', 'oacc-profiling', 'splay-tree', 'target'], ["oacc-parallel.c"]),
    ("oacc-host", "OpenACC host (oacc-host.c)", ['alloc', 'oacc-init'], ["oacc-host.c"]),
    ("oacc-init", "OpenACC init (oacc-init.c)", ['alloc', 'env', 'error', 'mutex', 'oacc-host', 'oacc-profiling', 'target'], ["oacc-init.c"]),
    ("oacc-mem", "OpenACC memory (oacc-mem.c)", ['error', 'mutex', 'oacc-async', 'oacc-init', 'oacc-profiling', 'splay-tree', 'target'], ["oacc-mem.c"]),
    ("oacc-async", "OpenACC async (oacc-async.c)", ['alloc', 'error', 'mutex', 'oacc-init', 'oacc-profiling'], ["oacc-async.c"]),
    ("oacc-plugin", "OpenACC plugin (oacc-plugin.c)", ['env', 'error', 'oacc-init', 'oacc-profiling'], ["oacc-plugin.c"]),
    ("oacc-cuda", "OpenACC CUDA glue (oacc-cuda.c)", ['env', 'error', 'mutex', 'oacc-async', 'oacc-init', 'oacc-profiling'], ["oacc-cuda.c"]),
    ("priority_queue", "task priority queue (priority_queue.c)", ['error'], ["priority_queue.c"]),
    ("affinity-fmt", "affinity formatting (affinity-fmt.c)", ['affinity', 'alloc', 'env', 'error', 'team', 'teams'], ["affinity-fmt.c"]),
    ("teams", "teams construct (teams.c)", ['env', 'team'], ["teams.c"]),
    ("simple-allocator", "simple allocator (simple-allocator.c)", ['libgomp-plugin', 'mutex'], ["simple-allocator.c"]),
    ("oacc-profiling", "OpenACC profiling (oacc-profiling.c)", ['alloc', 'env', 'error', 'mutex', 'oacc-init'], ["oacc-profiling.c"]),
    ("oacc-target", "OpenACC target (oacc-target.c)", [], ["oacc-target.c"]),
    ("target-indirect", "indirect call table (target-indirect.c)", [], ["target-indirect.c"]),
    ("target-cxa-dso-dtor", "CXA DSO destructor registration (target-cxa-dso-dtor.c)", [], ["target-cxa-dso-dtor.c"]),
    ("lock", "lock ABI (config/linux/lock.c, vpath linux wins over top lock.c)", ['mutex', 'team'], ["config/linux/lock.c"]),
    ("mutex", "mutex implementation (config/linux/mutex.c, vpath linux)", ['env'], ["config/linux/mutex.c"]),
    ("proc", "processor detection (config/linux/proc.c, vpath linux)", ['alloc', 'env', 'team'], ["config/linux/proc.c"]),
    ("sem", "semaphore implementation (config/linux/sem.c, vpath linux)", ['env', 'mutex'], ["config/linux/sem.c"]),
    ("bar", "barrier implementation (config/linux/bar.c, vpath linux)", ['env', 'mutex', 'task', 'team'], ["config/linux/bar.c"]),
    ("ptrlock", "pointer lock (config/linux/ptrlock.c, vpath linux)", ['env', 'mutex'], ["config/linux/ptrlock.c"]),
    ("affinity", "CPU affinity (config/linux/affinity.c, vpath linux)", ['affinity-fmt', 'env', 'error', 'proc', 'team'], ["config/linux/affinity.c"]),
    ("allocator", "allocator ABI (config/linux/allocator.c, vpath linux)", ['alloc', 'env', 'error', 'simple-allocator', 'target', 'team'], ["config/linux/allocator.c"]),
    ("time", "wall-clock time (config/posix/time.c, vpath posix)", [], ["config/posix/time.c"]),
]

GOMP_EDGES = {
    "affinity": {"affinity-fmt", "env", "error", "proc", "team"},
    "affinity-fmt": {"affinity", "alloc", "env", "error", "team", "teams"},
    "alloc": {"error"},
    "allocator": {"alloc", "env", "error", "simple-allocator", "target", "team"},
    "atomic": {"mutex"},
    "bar": {"env", "mutex", "task", "team"},
    "barrier": {"bar", "team"},
    "critical": {"mutex"},
    "env": {"affinity", "affinity-fmt", "alloc", "allocator", "error", "oacc-init", "oacc-profiling", "proc", "target", "team"},
    "error": {"env"},
    "fortran": {"affinity", "affinity-fmt", "alloc", "allocator", "env", "icv", "icv-device", "lock", "parallel", "proc", "target", "task", "team", "teams", "time"},
    "icv": {"affinity", "env", "parallel", "team"},
    "icv-device": {"env", "target", "team"},
    "iter": {"team"},
    "iter_ull": {"team"},
    "libgomp-plugin": {"alloc", "env", "error", "target"},
    "lock": {"mutex", "team"},
    "loop": {"alloc", "env", "iter", "mutex", "ordered", "parallel", "ptrlock", "task", "team", "work"},
    "loop_ull": {"alloc", "env", "iter_ull", "mutex", "ordered", "ptrlock", "task", "team", "work"},
    "mutex": {"env"},
    "oacc-async": {"alloc", "error", "mutex", "oacc-init", "oacc-profiling"},
    "oacc-cuda": {"env", "error", "mutex", "oacc-async", "oacc-init", "oacc-profiling"},
    "oacc-host": {"alloc", "oacc-init"},
    "oacc-init": {"alloc", "env", "error", "mutex", "oacc-host", "oacc-profiling", "target"},
    "oacc-mem": {"error", "mutex", "oacc-async", "oacc-init", "oacc-profiling", "splay-tree", "target"},
    "oacc-parallel": {"env", "error", "mutex", "oacc-async", "oacc-init", "oacc-mem", "oacc-profiling", "splay-tree", "target"},
    "oacc-plugin": {"env", "error", "oacc-init", "oacc-profiling"},
    "oacc-profiling": {"alloc", "env", "error", "mutex", "oacc-init"},
    "ordered": {"alloc", "sem", "team"},
    "parallel": {"bar", "env", "mutex", "proc", "task", "team"},
    "priority_queue": {"error"},
    "proc": {"alloc", "env", "team"},
    "ptrlock": {"env", "mutex"},
    "scope": {"ptrlock", "task", "team", "work"},
    "sections": {"alloc", "iter", "parallel", "ptrlock", "task", "team", "work"},
    "sem": {"env", "mutex"},
    "simple-allocator": {"libgomp-plugin", "mutex"},
    "single": {"bar", "ptrlock", "team", "work"},
    "splay-tree": {"error"},
    "target": {"alloc", "env", "error", "icv-device", "mutex", "oacc-async", "splay-tree", "task", "team"},
    "task": {"alloc", "bar", "env", "error", "mutex", "priority_queue", "sem", "target", "team"},
    "team": {"affinity", "affinity-fmt", "alloc", "bar", "env", "error", "ptrlock", "task", "work"},
    "teams": {"env", "team"},
    "work": {"alloc", "bar", "ptrlock", "team"},
}

GOMP_EXTERNAL = {}   # libc/pthread only

GOMP_HEADERS = [
    "libgomp/libgomp.h", "libgomp/libgomp_g.h", "libgomp/libgomp-plugin.h",
    "libgomp/libgomp-plugin.c", "libgomp/oacc-int.h", "libgomp/oacc-plugin.h",
    "libgomp/omp.h.in", "libgomp/libgomp_f.h.in", "libgomp/openacc.h",
    "libgomp/acc_prof.h", "libgomp/alloc_cache.h", "libgomp/hashtab.h",
    "libgomp/priority_queue.h", "libgomp/splay-tree.h", "libgomp/secure_getenv.h",
    "libgomp/openacc_lib.h",
    "libgomp/config/linux/omp-lock.h", "libgomp/config/posix/omp-lock.h",
    "include/gomp-constants.h", "include/hashtab.h",
]


# --------------------------------------------------------------- sanitizer-common
# Oracle = libsanitizer/sanitizer_common/Makefile.am real construction (gcc 16.2,
# x86_64-linux): libsanitizer_common.la = sanitizer_common_files, 63 TUs in one
# flat list (platform selection is INTERNAL #if guards - mac/win/bsd/solaris/
# netbsd/s390/sparc TUs compile to near-empty objects on linux). Dir extras
# (chained_origin_depot/common_nolibc/type_traits/fuchsia*/win_thunk, 16 files)
# are NOT wired in this gcc version's Makefile.am/in - LLVM-sync leftovers, out
# of manifest. SANITIZER_COMMON_TARGET_DEPENDENT_OBJECTS is EMPTY on
# x86_64-linux (configure.tgt). Flags: -std=gnu++17 -fPIC -fno-builtin
# -fno-exceptions -fno-rtti -fvisibility=hidden + -D_GNU_SOURCE -D_DEBUG
# -D__STDC_{CONSTANT,FORMAT,LIMIT}_MACROS + LIBBACKTRACE face
# (-DSANITIZER_LIBBACKTRACE -DSANITIZER_CP_DEMANGLE -I libbacktrace -I include
# -include backtrace-rename.h). nm-frozen edges (40/63 have intra edges): hubs
# sanitizer_termination(37)/libc(34)/common(34)/linux(33)/posix(31)/printf(30)/
# file(29)/flags(19). Remaining undefineds = libc/pthread + interception
# (real_sigaction/internal_pthread_*) + embedder hooks (__sanitizer_symbolize_*
# family implemented by the embedding runtime asan/lsan/tsan).
SANCOMMON_MANIFEST = [
    "sancov_flags.cpp",
    "sanitizer_allocator.cpp",
    "sanitizer_allocator_checks.cpp",
    "sanitizer_allocator_report.cpp",
    "sanitizer_common.cpp",
    "sanitizer_common_libcdep.cpp",
    "sanitizer_coverage_libcdep_new.cpp",
    "sanitizer_deadlock_detector1.cpp",
    "sanitizer_deadlock_detector2.cpp",
    "sanitizer_dl.cpp",
    "sanitizer_errno.cpp",
    "sanitizer_file.cpp",
    "sanitizer_flags.cpp",
    "sanitizer_flag_parser.cpp",
    "sanitizer_libc.cpp",
    "sanitizer_libignore.cpp",
    "sanitizer_linux.cpp",
    "sanitizer_linux_libcdep.cpp",
    "sanitizer_linux_s390.cpp",
    "sanitizer_mac.cpp",
    "sanitizer_mac_libcdep.cpp",
    "sanitizer_mutex.cpp",
    "sanitizer_netbsd.cpp",
    "sanitizer_platform_limits_freebsd.cpp",
    "sanitizer_platform_limits_linux.cpp",
    "sanitizer_platform_limits_posix.cpp",
    "sanitizer_platform_limits_solaris.cpp",
    "sanitizer_posix.cpp",
    "sanitizer_posix_libcdep.cpp",
    "sanitizer_printf.cpp",
    "sanitizer_procmaps_bsd.cpp",
    "sanitizer_procmaps_common.cpp",
    "sanitizer_procmaps_linux.cpp",
    "sanitizer_procmaps_mac.cpp",
    "sanitizer_procmaps_solaris.cpp",
    "sanitizer_range.cpp",
    "sanitizer_solaris.cpp",
    "sanitizer_stack_store.cpp",
    "sanitizer_stackdepot.cpp",
    "sanitizer_stacktrace.cpp",
    "sanitizer_stacktrace_libcdep.cpp",
    "sanitizer_stacktrace_sparc.cpp",
    "sanitizer_symbolizer_mac.cpp",
    "sanitizer_symbolizer_report.cpp",
    "sanitizer_stacktrace_printer.cpp",
    "sanitizer_stoptheworld_linux_libcdep.cpp",
    "sanitizer_stoptheworld_mac.cpp",
    "sanitizer_suppressions.cpp",
    "sanitizer_symbolizer.cpp",
    "sanitizer_symbolizer_libbacktrace.cpp",
    "sanitizer_symbolizer_libcdep.cpp",
    "sanitizer_symbolizer_markup.cpp",
    "sanitizer_symbolizer_posix_libcdep.cpp",
    "sanitizer_symbolizer_win.cpp",
    "sanitizer_termination.cpp",
    "sanitizer_thread_arg_retval.cpp",
    "sanitizer_thread_history.cpp",
    "sanitizer_thread_registry.cpp",
    "sanitizer_tls_get_addr.cpp",
    "sanitizer_unwind_linux_libcdep.cpp",
    "sanitizer_unwind_win.cpp",
    "sanitizer_win.cpp",
    "sanitizer_win_interception.cpp",
]

SANCOMMON_UNITS = [
    ("sancov_flags", "sanitizer common sancov_flags (sancov_flags.cpp)", ['sanitizer_allocator', 'sanitizer_flag_parser', 'sanitizer_libc', 'sanitizer_printf'], ["sancov_flags.cpp"]),
    ("sanitizer_allocator", "sanitizer common allocator (sanitizer_allocator.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_allocator.cpp"]),
    ("sanitizer_allocator_checks", "sanitizer common allocator_checks (sanitizer_allocator_checks.cpp)", [], ["sanitizer_allocator_checks.cpp"]),
    ("sanitizer_allocator_report", "sanitizer common allocator_report (sanitizer_allocator_report.cpp)", ['sanitizer_allocator', 'sanitizer_common', 'sanitizer_linux', 'sanitizer_printf', 'sanitizer_stacktrace_libcdep', 'sanitizer_symbolizer_report', 'sanitizer_termination'], ["sanitizer_allocator_report.cpp"]),
    ("sanitizer_common", "sanitizer common common (sanitizer_common.cpp)", ['sanitizer_allocator', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_common.cpp"]),
    ("sanitizer_common_libcdep", "sanitizer common common_libcdep (sanitizer_common_libcdep.cpp)", ['sanitizer_allocator', 'sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_linux_libcdep', 'sanitizer_posix', 'sanitizer_posix_libcdep', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_common_libcdep.cpp"]),
    ("sanitizer_coverage_libcdep_new", "sanitizer common coverage_libcdep_new (sanitizer_coverage_libcdep_new.cpp)", ['sancov_flags', 'sanitizer_allocator', 'sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_posix', 'sanitizer_posix_libcdep', 'sanitizer_printf', 'sanitizer_stacktrace_libcdep', 'sanitizer_termination'], ["sanitizer_coverage_libcdep_new.cpp"]),
    ("sanitizer_deadlock_detector1", "sanitizer common deadlock_detector1 (sanitizer_deadlock_detector1.cpp)", ['sanitizer_allocator', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_deadlock_detector1.cpp"]),
    ("sanitizer_deadlock_detector2", "sanitizer common deadlock_detector2 (sanitizer_deadlock_detector2.cpp)", [], ["sanitizer_deadlock_detector2.cpp"]),
    ("sanitizer_dl", "sanitizer common dl (sanitizer_dl.cpp)", ['sanitizer_common'], ["sanitizer_dl.cpp"]),
    ("sanitizer_errno", "sanitizer common errno (sanitizer_errno.cpp)", [], ["sanitizer_errno.cpp"]),
    ("sanitizer_file", "sanitizer common file (sanitizer_file.cpp)", ['sanitizer_common', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_posix_libcdep', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_file.cpp"]),
    ("sanitizer_flags", "sanitizer common flags (sanitizer_flags.cpp)", ['sanitizer_allocator', 'sanitizer_common', 'sanitizer_flag_parser', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_linux_libcdep', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_flags.cpp"]),
    ("sanitizer_flag_parser", "sanitizer common flag_parser (sanitizer_flag_parser.cpp)", ['sanitizer_allocator', 'sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_flag_parser.cpp"]),
    ("sanitizer_libc", "sanitizer common libc (sanitizer_libc.cpp)", ['sanitizer_allocator', 'sanitizer_termination'], ["sanitizer_libc.cpp"]),
    ("sanitizer_libignore", "sanitizer common libignore (sanitizer_libignore.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_linux_libcdep', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_libignore.cpp"]),
    ("sanitizer_linux", "sanitizer common linux (sanitizer_linux.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux_libcdep', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_linux.cpp"]),
    ("sanitizer_linux_libcdep", "sanitizer common linux_libcdep (sanitizer_linux_libcdep.cpp)", ['sanitizer_common', 'sanitizer_common_libcdep', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_posix', 'sanitizer_posix_libcdep', 'sanitizer_printf', 'sanitizer_procmaps_common', 'sanitizer_procmaps_linux', 'sanitizer_termination'], ["sanitizer_linux_libcdep.cpp"]),
    ("sanitizer_linux_s390", "sanitizer common linux_s390 (sanitizer_linux_s390.cpp)", [], ["sanitizer_linux_s390.cpp"]),
    ("sanitizer_mac", "sanitizer common mac (sanitizer_mac.cpp)", [], ["sanitizer_mac.cpp"]),
    ("sanitizer_mac_libcdep", "sanitizer common mac_libcdep (sanitizer_mac_libcdep.cpp)", [], ["sanitizer_mac_libcdep.cpp"]),
    ("sanitizer_mutex", "sanitizer common mutex (sanitizer_mutex.cpp)", ['sanitizer_linux', 'sanitizer_termination'], ["sanitizer_mutex.cpp"]),
    ("sanitizer_netbsd", "sanitizer common netbsd (sanitizer_netbsd.cpp)", [], ["sanitizer_netbsd.cpp"]),
    ("sanitizer_platform_limits_freebsd", "sanitizer common platform_limits_freebsd (sanitizer_platform_limits_freebsd.cpp)", [], ["sanitizer_platform_limits_freebsd.cpp"]),
    ("sanitizer_platform_limits_linux", "sanitizer common platform_limits_linux (sanitizer_platform_limits_linux.cpp)", [], ["sanitizer_platform_limits_linux.cpp"]),
    ("sanitizer_platform_limits_posix", "sanitizer common platform_limits_posix (sanitizer_platform_limits_posix.cpp)", [], ["sanitizer_platform_limits_posix.cpp"]),
    ("sanitizer_platform_limits_solaris", "sanitizer common platform_limits_solaris (sanitizer_platform_limits_solaris.cpp)", [], ["sanitizer_platform_limits_solaris.cpp"]),
    ("sanitizer_posix", "sanitizer common posix (sanitizer_posix.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_mutex', 'sanitizer_printf', 'sanitizer_procmaps_common', 'sanitizer_procmaps_linux', 'sanitizer_termination'], ["sanitizer_posix.cpp"]),
    ("sanitizer_posix_libcdep", "sanitizer common posix_libcdep (sanitizer_posix_libcdep.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_linux_libcdep', 'sanitizer_platform_limits_posix', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_procmaps_common', 'sanitizer_termination'], ["sanitizer_posix_libcdep.cpp"]),
    ("sanitizer_printf", "sanitizer common printf (sanitizer_printf.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_linux_libcdep', 'sanitizer_posix', 'sanitizer_termination'], ["sanitizer_printf.cpp"]),
    ("sanitizer_procmaps_bsd", "sanitizer common procmaps_bsd (sanitizer_procmaps_bsd.cpp)", [], ["sanitizer_procmaps_bsd.cpp"]),
    ("sanitizer_procmaps_common", "sanitizer common procmaps_common (sanitizer_procmaps_common.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_procmaps_linux', 'sanitizer_termination'], ["sanitizer_procmaps_common.cpp"]),
    ("sanitizer_procmaps_linux", "sanitizer common procmaps_linux (sanitizer_procmaps_linux.cpp)", ['sanitizer_file', 'sanitizer_libc', 'sanitizer_procmaps_common', 'sanitizer_termination'], ["sanitizer_procmaps_linux.cpp"]),
    ("sanitizer_procmaps_mac", "sanitizer common procmaps_mac (sanitizer_procmaps_mac.cpp)", [], ["sanitizer_procmaps_mac.cpp"]),
    ("sanitizer_procmaps_solaris", "sanitizer common procmaps_solaris (sanitizer_procmaps_solaris.cpp)", [], ["sanitizer_procmaps_solaris.cpp"]),
    ("sanitizer_range", "sanitizer common range (sanitizer_range.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_posix', 'sanitizer_termination'], ["sanitizer_range.cpp"]),
    ("sanitizer_solaris", "sanitizer common solaris (sanitizer_solaris.cpp)", [], ["sanitizer_solaris.cpp"]),
    ("sanitizer_stack_store", "sanitizer common stack_store (sanitizer_stack_store.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_stack_store.cpp"]),
    ("sanitizer_stackdepot", "sanitizer common stackdepot (sanitizer_stackdepot.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_linux_libcdep', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_stack_store', 'sanitizer_stacktrace_libcdep', 'sanitizer_termination'], ["sanitizer_stackdepot.cpp"]),
    ("sanitizer_stacktrace", "sanitizer common stacktrace (sanitizer_stacktrace.cpp)", ['sanitizer_common', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_termination'], ["sanitizer_stacktrace.cpp"]),
    ("sanitizer_stacktrace_libcdep", "sanitizer common stacktrace_libcdep (sanitizer_stacktrace_libcdep.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_stacktrace', 'sanitizer_stacktrace_printer', 'sanitizer_symbolizer', 'sanitizer_symbolizer_libcdep', 'sanitizer_termination', 'sanitizer_unwind_linux_libcdep'], ["sanitizer_stacktrace_libcdep.cpp"]),
    ("sanitizer_stacktrace_sparc", "sanitizer common stacktrace_sparc (sanitizer_stacktrace_sparc.cpp)", [], ["sanitizer_stacktrace_sparc.cpp"]),
    ("sanitizer_symbolizer_mac", "sanitizer common symbolizer_mac (sanitizer_symbolizer_mac.cpp)", [], ["sanitizer_symbolizer_mac.cpp"]),
    ("sanitizer_symbolizer_report", "sanitizer common symbolizer_report (sanitizer_symbolizer_report.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_linux_libcdep', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_posix_libcdep', 'sanitizer_printf', 'sanitizer_procmaps_common', 'sanitizer_procmaps_linux', 'sanitizer_stacktrace_libcdep', 'sanitizer_stacktrace_printer', 'sanitizer_symbolizer', 'sanitizer_symbolizer_libcdep', 'sanitizer_termination'], ["sanitizer_symbolizer_report.cpp"]),
    ("sanitizer_stacktrace_printer", "sanitizer common stacktrace_printer (sanitizer_stacktrace_printer.cpp)", ['sanitizer_allocator', 'sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_symbolizer_markup', 'sanitizer_termination'], ["sanitizer_stacktrace_printer.cpp"]),
    ("sanitizer_stoptheworld_linux_libcdep", "sanitizer common stoptheworld_linux_libcdep (sanitizer_stoptheworld_linux_libcdep.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_stoptheworld_linux_libcdep.cpp"]),
    ("sanitizer_stoptheworld_mac", "sanitizer common stoptheworld_mac (sanitizer_stoptheworld_mac.cpp)", [], ["sanitizer_stoptheworld_mac.cpp"]),
    ("sanitizer_suppressions", "sanitizer common suppressions (sanitizer_suppressions.cpp)", ['sanitizer_allocator', 'sanitizer_common', 'sanitizer_file', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_suppressions.cpp"]),
    ("sanitizer_symbolizer", "sanitizer common symbolizer (sanitizer_symbolizer.cpp)", ['sanitizer_allocator', 'sanitizer_common', 'sanitizer_file', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_posix', 'sanitizer_termination'], ["sanitizer_symbolizer.cpp"]),
    ("sanitizer_symbolizer_libbacktrace", "sanitizer common symbolizer_libbacktrace (sanitizer_symbolizer_libbacktrace.cpp)", [], ["sanitizer_symbolizer_libbacktrace.cpp"]),
    ("sanitizer_symbolizer_libcdep", "sanitizer common symbolizer_libcdep (sanitizer_symbolizer_libcdep.cpp)", ['sanitizer_allocator', 'sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_linux_libcdep', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_symbolizer', 'sanitizer_symbolizer_posix_libcdep', 'sanitizer_termination'], ["sanitizer_symbolizer_libcdep.cpp"]),
    ("sanitizer_symbolizer_markup", "sanitizer common symbolizer_markup (sanitizer_symbolizer_markup.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_symbolizer', 'sanitizer_symbolizer_libcdep', 'sanitizer_termination'], ["sanitizer_symbolizer_markup.cpp"]),
    ("sanitizer_symbolizer_posix_libcdep", "sanitizer common symbolizer_posix_libcdep (sanitizer_symbolizer_posix_libcdep.cpp)", ['sanitizer_allocator', 'sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_posix', 'sanitizer_posix_libcdep', 'sanitizer_printf', 'sanitizer_symbolizer', 'sanitizer_symbolizer_libbacktrace', 'sanitizer_symbolizer_libcdep', 'sanitizer_symbolizer_markup', 'sanitizer_termination'], ["sanitizer_symbolizer_posix_libcdep.cpp"]),
    ("sanitizer_symbolizer_win", "sanitizer common symbolizer_win (sanitizer_symbolizer_win.cpp)", [], ["sanitizer_symbolizer_win.cpp"]),
    ("sanitizer_termination", "sanitizer common termination (sanitizer_termination.cpp)", ['sanitizer_common', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_posix_libcdep', 'sanitizer_printf'], ["sanitizer_termination.cpp"]),
    ("sanitizer_thread_arg_retval", "sanitizer common thread_arg_retval (sanitizer_thread_arg_retval.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_flags', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_thread_arg_retval.cpp"]),
    ("sanitizer_thread_history", "sanitizer common thread_history (sanitizer_thread_history.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_stackdepot', 'sanitizer_stacktrace_libcdep', 'sanitizer_termination', 'sanitizer_thread_registry'], ["sanitizer_thread_history.cpp"]),
    ("sanitizer_thread_registry", "sanitizer common thread_registry (sanitizer_thread_registry.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_mutex', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_thread_registry.cpp"]),
    ("sanitizer_tls_get_addr", "sanitizer common tls_get_addr (sanitizer_tls_get_addr.cpp)", ['sanitizer_common', 'sanitizer_flags', 'sanitizer_posix', 'sanitizer_printf', 'sanitizer_termination'], ["sanitizer_tls_get_addr.cpp"]),
    ("sanitizer_unwind_linux_libcdep", "sanitizer common unwind_linux_libcdep (sanitizer_unwind_linux_libcdep.cpp)", ['sanitizer_common', 'sanitizer_file', 'sanitizer_libc', 'sanitizer_linux', 'sanitizer_posix', 'sanitizer_stacktrace', 'sanitizer_termination'], ["sanitizer_unwind_linux_libcdep.cpp"]),
    ("sanitizer_unwind_win", "sanitizer common unwind_win (sanitizer_unwind_win.cpp)", [], ["sanitizer_unwind_win.cpp"]),
    ("sanitizer_win", "sanitizer common win (sanitizer_win.cpp)", [], ["sanitizer_win.cpp"]),
    ("sanitizer_win_interception", "sanitizer common win_interception (sanitizer_win_interception.cpp)", [], ["sanitizer_win_interception.cpp"]),
]

SANCOMMON_EDGES = {
    "sancov_flags": {"sanitizer_allocator", "sanitizer_flag_parser", "sanitizer_libc", "sanitizer_printf"},
    "sanitizer_allocator": {"sanitizer_common", "sanitizer_file", "sanitizer_libc", "sanitizer_linux", "sanitizer_mutex", "sanitizer_posix", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_allocator_report": {"sanitizer_allocator", "sanitizer_common", "sanitizer_linux", "sanitizer_printf", "sanitizer_stacktrace_libcdep", "sanitizer_symbolizer_report", "sanitizer_termination"},
    "sanitizer_common": {"sanitizer_allocator", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_posix", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_common_libcdep": {"sanitizer_allocator", "sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_linux_libcdep", "sanitizer_posix", "sanitizer_posix_libcdep", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_coverage_libcdep_new": {"sancov_flags", "sanitizer_allocator", "sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_posix", "sanitizer_posix_libcdep", "sanitizer_printf", "sanitizer_stacktrace_libcdep", "sanitizer_termination"},
    "sanitizer_deadlock_detector1": {"sanitizer_allocator", "sanitizer_mutex", "sanitizer_posix", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_dl": {"sanitizer_common"},
    "sanitizer_file": {"sanitizer_common", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_mutex", "sanitizer_posix", "sanitizer_posix_libcdep", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_flag_parser": {"sanitizer_allocator", "sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_posix", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_flags": {"sanitizer_allocator", "sanitizer_common", "sanitizer_flag_parser", "sanitizer_libc", "sanitizer_linux", "sanitizer_linux_libcdep", "sanitizer_posix", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_libc": {"sanitizer_allocator", "sanitizer_termination"},
    "sanitizer_libignore": {"sanitizer_common", "sanitizer_file", "sanitizer_libc", "sanitizer_linux", "sanitizer_linux_libcdep", "sanitizer_mutex", "sanitizer_posix", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_linux": {"sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux_libcdep", "sanitizer_posix", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_linux_libcdep": {"sanitizer_common", "sanitizer_common_libcdep", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_posix", "sanitizer_posix_libcdep", "sanitizer_printf", "sanitizer_procmaps_common", "sanitizer_procmaps_linux", "sanitizer_termination"},
    "sanitizer_mutex": {"sanitizer_linux", "sanitizer_termination"},
    "sanitizer_posix": {"sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_mutex", "sanitizer_printf", "sanitizer_procmaps_common", "sanitizer_procmaps_linux", "sanitizer_termination"},
    "sanitizer_posix_libcdep": {"sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_linux_libcdep", "sanitizer_platform_limits_posix", "sanitizer_posix", "sanitizer_printf", "sanitizer_procmaps_common", "sanitizer_termination"},
    "sanitizer_printf": {"sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_linux_libcdep", "sanitizer_posix", "sanitizer_termination"},
    "sanitizer_procmaps_common": {"sanitizer_common", "sanitizer_file", "sanitizer_libc", "sanitizer_linux", "sanitizer_mutex", "sanitizer_posix", "sanitizer_procmaps_linux", "sanitizer_termination"},
    "sanitizer_procmaps_linux": {"sanitizer_file", "sanitizer_libc", "sanitizer_procmaps_common", "sanitizer_termination"},
    "sanitizer_range": {"sanitizer_common", "sanitizer_file", "sanitizer_libc", "sanitizer_linux", "sanitizer_posix", "sanitizer_termination"},
    "sanitizer_stack_store": {"sanitizer_common", "sanitizer_file", "sanitizer_libc", "sanitizer_linux", "sanitizer_mutex", "sanitizer_posix", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_stackdepot": {"sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_linux_libcdep", "sanitizer_mutex", "sanitizer_posix", "sanitizer_printf", "sanitizer_stack_store", "sanitizer_stacktrace_libcdep", "sanitizer_termination"},
    "sanitizer_stacktrace": {"sanitizer_common", "sanitizer_libc", "sanitizer_linux", "sanitizer_termination"},
    "sanitizer_stacktrace_libcdep": {"sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_posix", "sanitizer_printf", "sanitizer_stacktrace", "sanitizer_stacktrace_printer", "sanitizer_symbolizer", "sanitizer_symbolizer_libcdep", "sanitizer_termination", "sanitizer_unwind_linux_libcdep"},
    "sanitizer_stacktrace_printer": {"sanitizer_allocator", "sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_mutex", "sanitizer_posix", "sanitizer_printf", "sanitizer_symbolizer_markup", "sanitizer_termination"},
    "sanitizer_stoptheworld_linux_libcdep": {"sanitizer_common", "sanitizer_file", "sanitizer_libc", "sanitizer_linux", "sanitizer_mutex", "sanitizer_posix", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_suppressions": {"sanitizer_allocator", "sanitizer_common", "sanitizer_file", "sanitizer_libc", "sanitizer_linux", "sanitizer_posix", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_symbolizer": {"sanitizer_allocator", "sanitizer_common", "sanitizer_file", "sanitizer_libc", "sanitizer_linux", "sanitizer_posix", "sanitizer_termination"},
    "sanitizer_symbolizer_libcdep": {"sanitizer_allocator", "sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_linux_libcdep", "sanitizer_mutex", "sanitizer_posix", "sanitizer_printf", "sanitizer_symbolizer", "sanitizer_symbolizer_posix_libcdep", "sanitizer_termination"},
    "sanitizer_symbolizer_markup": {"sanitizer_common", "sanitizer_file", "sanitizer_libc", "sanitizer_linux", "sanitizer_posix", "sanitizer_printf", "sanitizer_symbolizer", "sanitizer_symbolizer_libcdep", "sanitizer_termination"},
    "sanitizer_symbolizer_posix_libcdep": {"sanitizer_allocator", "sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_posix", "sanitizer_posix_libcdep", "sanitizer_printf", "sanitizer_symbolizer", "sanitizer_symbolizer_libbacktrace", "sanitizer_symbolizer_libcdep", "sanitizer_symbolizer_markup", "sanitizer_termination"},
    "sanitizer_symbolizer_report": {"sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_linux_libcdep", "sanitizer_mutex", "sanitizer_posix", "sanitizer_posix_libcdep", "sanitizer_printf", "sanitizer_procmaps_common", "sanitizer_procmaps_linux", "sanitizer_stacktrace_libcdep", "sanitizer_stacktrace_printer", "sanitizer_symbolizer", "sanitizer_symbolizer_libcdep", "sanitizer_termination"},
    "sanitizer_termination": {"sanitizer_common", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_posix_libcdep", "sanitizer_printf"},
    "sanitizer_thread_arg_retval": {"sanitizer_common", "sanitizer_file", "sanitizer_flags", "sanitizer_libc", "sanitizer_linux", "sanitizer_mutex", "sanitizer_posix", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_thread_history": {"sanitizer_common", "sanitizer_file", "sanitizer_libc", "sanitizer_linux", "sanitizer_mutex", "sanitizer_posix", "sanitizer_printf", "sanitizer_stackdepot", "sanitizer_stacktrace_libcdep", "sanitizer_termination", "sanitizer_thread_registry"},
    "sanitizer_thread_registry": {"sanitizer_common", "sanitizer_file", "sanitizer_libc", "sanitizer_linux", "sanitizer_mutex", "sanitizer_posix", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_tls_get_addr": {"sanitizer_common", "sanitizer_flags", "sanitizer_posix", "sanitizer_printf", "sanitizer_termination"},
    "sanitizer_unwind_linux_libcdep": {"sanitizer_common", "sanitizer_file", "sanitizer_libc", "sanitizer_linux", "sanitizer_posix", "sanitizer_stacktrace", "sanitizer_termination"},
}

SANCOMMON_EXTERNAL = {}   # libc/pthread + libsanitizer/interception + embedder hooks

SANCOMMON_HEADERS = [
    "libsanitizer/sanitizer_common/sanitizer_common.h",
    "libsanitizer/sanitizer_common/sanitizer_allocator.h",
    "libsanitizer/sanitizer_common/sanitizer_libc.h",
    "libsanitizer/sanitizer_common/sanitizer_platform.h",
    "libsanitizer/sanitizer_common/sanitizer_platform_limits_posix.h",
    "libsanitizer/sanitizer_common/sanitizer_flag_parser.h",
    "libsanitizer/sanitizer_common/sanitizer_flags.inc",
    "libsanitizer/sanitizer_common/sanitizer_common_interface.inc",
    "libsanitizer/include/sanitizer/common_interface_defs.h",
    "libsanitizer/libbacktrace/backtrace-rename.h",
    "libsanitizer/libbacktrace/backtrace-supported.h.in",
    "libsanitizer/sanitizer_common/sanitizer_common_syscalls.inc",
]


# --------------------------------------------------------- sanitizer-interception
# Oracle = libsanitizer/interception/Makefile.am: libinterception.la =
# interception_linux.cpp + interception_mac.cpp + interception_win.cpp +
# interception_type_test.cpp (platform selection internal #if guards). 4 TUs,
# nm-frozen: zero intra edges, zero cross-family edges - the interception ABI
# (InterceptFunction x2 overloads on linux) is what the sanitizer runtimes call
# to patch GOT/PLT entries. The REAL(func) override symbols sanitizer_common
# leaves weakly undefined (real_sigaction) live there as weak definitions.

SANINTC_MANIFEST = [
    "interception_linux.cpp", "interception_mac.cpp",
    "interception_win.cpp", "interception_type_test.cpp",
]

SANINTC_UNITS = [
    ("interception_linux", "linux interception engine (interception_linux.cpp, InterceptFunction x2)", [], ["interception_linux.cpp"]),
    ("interception_mac", "mac interception stubs (interception_mac.cpp)", [], ["interception_mac.cpp"]),
    ("interception_win", "win interception stubs (interception_win.cpp)", [], ["interception_win.cpp"]),
    ("interception_type_test", "interception ABI type check (interception_type_test.cpp)", [], ["interception_type_test.cpp"]),
]

SANINTC_EDGES = {}
SANINTC_EXTERNAL = {}   # libc/dl only

SANINTC_HEADERS = [
    "libsanitizer/interception/interception.h",
    "libsanitizer/interception/interception_linux.h",
    "libsanitizer/interception/interception_mac.h",
    "libsanitizer/interception/interception_win.h",
]


# --------------------------------------------------------------------- liblsan
# Oracle = libsanitizer/lsan/Makefile.am (x86_64-linux, LSAN_SUPPORTED=yes):
# liblsan_la = lsan_files = 11 TUs (lsan_common lsan_common_linux lsan_common_mac
# lsan lsan_linux lsan_mac lsan_malloc_mac lsan_allocator lsan_interceptors
# lsan_thread lsan_posix) + lsan_preinit.cpp (built separately into
# liblsan_preinit.o, installed as nodist_toolexeclib_HEADERS - early-init object
# linked into user binaries) = 12 TUs. LIBADD = sanitizer_common.la +
# interception.la + libbacktrace.la (LIBBACKTRACE_SUPPORTED). Dir extras
# lsan_common_fuchsia.cpp/lsan_fuchsia.cpp NOT wired (out of scope).
# Cross-family nm edges are EXACT whole-port consume dependencies on
# sanitizer-common-* atoms and the interception atom. Embedder hooks
# __lsan_default_suppressions/__lsan_is_turned_off documented consumer contract.
LSAN_MANIFEST = [
    "lsan.cpp",
    "lsan_linux.cpp",
    "lsan_mac.cpp",
    "lsan_malloc_mac.cpp",
    "lsan_allocator.cpp",
    "lsan_interceptors.cpp",
    "lsan_thread.cpp",
    "lsan_posix.cpp",
    "lsan_common.cpp",
    "lsan_common_linux.cpp",
    "lsan_common_mac.cpp",
    "lsan_preinit.cpp",
]

LSAN_UNITS = [
    ("lsan", "LSan runtime entry and init (lsan.cpp)", ['lsan_allocator', 'lsan_common', 'lsan_interceptors', 'lsan_linux', 'lsan_posix', 'lsan_thread'], ["lsan.cpp"]),
    ("lsan_linux", "linux thread/locals (lsan_linux.cpp)", [], ["lsan_linux.cpp"]),
    ("lsan_mac", "mac stubs (lsan_mac.cpp)", [], ["lsan_mac.cpp"]),
    ("lsan_malloc_mac", "mac malloc stubs (lsan_malloc_mac.cpp)", [], ["lsan_malloc_mac.cpp"]),
    ("lsan_allocator", "LSan allocator (lsan_allocator.cpp)", ['lsan_common_linux', 'lsan_linux'], ["lsan_allocator.cpp"]),
    ("lsan_interceptors", "malloc interception (lsan_interceptors.cpp)", ['lsan', 'lsan_allocator', 'lsan_common', 'lsan_common_linux', 'lsan_linux', 'lsan_posix', 'lsan_thread'], ["lsan_interceptors.cpp"]),
    ("lsan_thread", "LSan thread state (lsan_thread.cpp)", ['lsan_allocator', 'lsan_linux', 'lsan_posix'], ["lsan_thread.cpp"]),
    ("lsan_posix", "posix machinery (lsan_posix.cpp)", ['lsan', 'lsan_allocator', 'lsan_common', 'lsan_linux', 'lsan_thread'], ["lsan_posix.cpp"]),
    ("lsan_common", "LSan common core (lsan_common.cpp)", ['lsan', 'lsan_allocator', 'lsan_common_linux', 'lsan_posix', 'lsan_thread'], ["lsan_common.cpp"]),
    ("lsan_common_linux", "LSan common linux (lsan_common_linux.cpp)", ['lsan_allocator', 'lsan_common', 'lsan_thread'], ["lsan_common_linux.cpp"]),
    ("lsan_common_mac", "LSan common mac stubs (lsan_common_mac.cpp)", [], ["lsan_common_mac.cpp"]),
    ("lsan_preinit", "preinit_array early init (lsan_preinit.cpp -> liblsan_preinit.o)", ['lsan'], ["lsan_preinit.cpp"]),
]

LSAN_EDGES = {
    "lsan": {"lsan_allocator", "lsan_common", "lsan_interceptors", "lsan_linux", "lsan_posix", "lsan_thread"},
    "lsan_allocator": {"lsan_common_linux", "lsan_linux"},
    "lsan_common": {"lsan", "lsan_allocator", "lsan_common_linux", "lsan_posix", "lsan_thread"},
    "lsan_common_linux": {"lsan_allocator", "lsan_common", "lsan_thread"},
    "lsan_interceptors": {"lsan", "lsan_allocator", "lsan_common", "lsan_common_linux", "lsan_linux", "lsan_posix", "lsan_thread"},
    "lsan_posix": {"lsan", "lsan_allocator", "lsan_common", "lsan_linux", "lsan_thread"},
    "lsan_preinit": {"lsan"},
    "lsan_thread": {"lsan_allocator", "lsan_linux", "lsan_posix"},
}

LSAN_EXTERNAL = {
    "lsan": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_coverage_libcdep_new", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flag_parser", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "lsan_allocator": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator_checks", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator_report", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "lsan_common": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_common_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flag_parser", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_procmaps_common", "ports/gcc--gnu/sanitizer-common-sanitizer_procmaps_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_range", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_suppressions", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_tls_get_addr"],
    "lsan_common_linux": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stoptheworld_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "lsan_interceptors": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator_report", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_platform_limits_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_arg_retval", "ports/gcc--gnu/sanitizer-interception-interception_linux"],
    "lsan_posix": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_registry", "ports/gcc--gnu/sanitizer-common-sanitizer_tls_get_addr"],
    "lsan_thread": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_arg_retval", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_history", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_registry", "ports/gcc--gnu/sanitizer-common-sanitizer_tls_get_addr"],
}

LSAN_HEADERS = [
    "libsanitizer/lsan/lsan.h", "libsanitizer/lsan/lsan_common.h",
    "libsanitizer/lsan/lsan_allocator.h", "libsanitizer/lsan/lsan_thread.h",
    "libsanitizer/lsan/lsan_posix.h", "libsanitizer/include/sanitizer/lsan_interface.h",
]


# --------------------------------------------------------------------- libasan
# Oracle = libsanitizer/asan/Makefile.am (x86_64-linux): libasan_la =
# asan_files = 29 .cpp + asan_interceptors_vfork.S (preprocessor-dispatched,
# includes sanitizer_common_interceptors_vfork_x86_64.inc.S on this target) +
# asan_preinit.cpp (installed libasan_preinit.o early-init object) = 31 TUs.
# LIBADD = sanitizer_common.la + lsan's libsanitizer_lsan.la (common part) +
# interception.la + libbacktrace.la. Dir extras NOT wired in gcc 16.2:
# asan_fuchsia/asan_globals_win/asan_malloc_win_thunk/asan_rtl_static/
# asan_win_common_runtime_thunk/asan_win_static_runtime_thunk .cpp and
# asan_rtl_x86_64.S (no references anywhere - dead file). Flags add
# -DASAN_HAS_EXCEPTIONS=1 -DASAN_NEEDS_SEGV=1 -DCAN_SANITIZE_UB=0
# -DASAN_HAS_CXA_RETHROW_PRIMARY_EXCEPTION=0 -fno-ipa-icf. nm-frozen edges
# (25/31 intra): hubs asan_fake_stack(20)/asan_rtl(17)/asan_flags(14)/
# asan_allocator(11)/asan_poisoning(11)/asan_report(11); 23 units carry exact
# whole-port cross-family deps on sanitizer-common-*, liblsan-* and
# sanitizer-interception-* atoms. Residual EXT = libc/pthread only.
ASAN_MANIFEST = [
    "asan_activation.cpp",
    "asan_allocator.cpp",
    "asan_debugging.cpp",
    "asan_descriptions.cpp",
    "asan_errors.cpp",
    "asan_fake_stack.cpp",
    "asan_flags.cpp",
    "asan_globals.cpp",
    "asan_interceptors.cpp",
    "asan_interceptors_memintrinsics.cpp",
    "asan_linux.cpp",
    "asan_mac.cpp",
    "asan_malloc_linux.cpp",
    "asan_malloc_mac.cpp",
    "asan_malloc_win.cpp",
    "asan_memory_profile.cpp",
    "asan_new_delete.cpp",
    "asan_poisoning.cpp",
    "asan_posix.cpp",
    "asan_premap_shadow.cpp",
    "asan_report.cpp",
    "asan_rtl.cpp",
    "asan_shadow_setup.cpp",
    "asan_stack.cpp",
    "asan_stats.cpp",
    "asan_suppressions.cpp",
    "asan_thread.cpp",
    "asan_win.cpp",
    "asan_win_dynamic_runtime_thunk.cpp",
    "asan_preinit.cpp",
    "asan_interceptors_vfork.S",
]

ASAN_UNITS = [
    ("asan_activation", "ASan activation (asan_activation.cpp)", ['asan_allocator', 'asan_fake_stack', 'asan_poisoning', 'asan_stack'], ["asan_activation.cpp"]),
    ("asan_allocator", "ASan allocator (asan_allocator.cpp)", ['asan_fake_stack', 'asan_flags', 'asan_interceptors_memintrinsics', 'asan_linux', 'asan_poisoning', 'asan_report', 'asan_rtl', 'asan_stack', 'asan_stats', 'asan_suppressions', 'asan_thread'], ["asan_allocator.cpp"]),
    ("asan_debugging", "ASan debugging API (asan_debugging.cpp)", ['asan_allocator', 'asan_descriptions', 'asan_fake_stack', 'asan_report'], ["asan_debugging.cpp"]),
    ("asan_descriptions", "error descriptions (asan_descriptions.cpp)", ['asan_allocator', 'asan_fake_stack', 'asan_flags', 'asan_globals', 'asan_report', 'asan_rtl', 'asan_thread'], ["asan_descriptions.cpp"]),
    ("asan_errors", "error reporting (asan_errors.cpp)", ['asan_descriptions', 'asan_fake_stack', 'asan_flags', 'asan_globals', 'asan_poisoning', 'asan_report', 'asan_rtl', 'asan_stack'], ["asan_errors.cpp"]),
    ("asan_fake_stack", "fake stack (asan_fake_stack.cpp)", ['asan_flags', 'asan_interceptors', 'asan_interceptors_memintrinsics', 'asan_linux', 'asan_poisoning', 'asan_rtl', 'asan_thread'], ["asan_fake_stack.cpp"]),
    ("asan_flags", "ASan flags (asan_flags.cpp)", ['asan_fake_stack'], ["asan_flags.cpp"]),
    ("asan_globals", "global registration (asan_globals.cpp)", ['asan_fake_stack', 'asan_flags', 'asan_interceptors_memintrinsics', 'asan_linux', 'asan_poisoning', 'asan_report', 'asan_rtl', 'asan_stack', 'asan_suppressions'], ["asan_globals.cpp"]),
    ("asan_interceptors", "libc interceptors (asan_interceptors.cpp)", ['asan_allocator', 'asan_fake_stack', 'asan_flags', 'asan_globals', 'asan_interceptors_memintrinsics', 'asan_interceptors_vfork', 'asan_linux', 'asan_malloc_linux', 'asan_poisoning', 'asan_report', 'asan_rtl', 'asan_stack', 'asan_suppressions', 'asan_thread'], ["asan_interceptors.cpp"]),
    ("asan_interceptors_memintrinsics", "memintrinsics interceptors (asan_interceptors_memintrinsics.cpp)", ['asan_fake_stack', 'asan_poisoning', 'asan_report', 'asan_rtl', 'asan_stack', 'asan_suppressions'], ["asan_interceptors_memintrinsics.cpp"]),
    ("asan_linux", "linux specifics (asan_linux.cpp)", ['asan_fake_stack', 'asan_flags', 'asan_rtl'], ["asan_linux.cpp"]),
    ("asan_mac", "mac stubs (asan_mac.cpp)", [], ["asan_mac.cpp"]),
    ("asan_malloc_linux", "linux malloc hooks (asan_malloc_linux.cpp)", ['asan_allocator', 'asan_fake_stack', 'asan_interceptors_memintrinsics', 'asan_rtl', 'asan_stack', 'asan_stats'], ["asan_malloc_linux.cpp"]),
    ("asan_malloc_mac", "mac malloc stubs (asan_malloc_mac.cpp)", [], ["asan_malloc_mac.cpp"]),
    ("asan_malloc_win", "win malloc stubs (asan_malloc_win.cpp)", [], ["asan_malloc_win.cpp"]),
    ("asan_memory_profile", "memory profile (asan_memory_profile.cpp)", ['asan_allocator', 'asan_stats'], ["asan_memory_profile.cpp"]),
    ("asan_new_delete", "C++ new/delete interception (asan_new_delete.cpp)", ['asan_allocator', 'asan_fake_stack', 'asan_report', 'asan_stack'], ["asan_new_delete.cpp"]),
    ("asan_poisoning", "poisoning API (asan_poisoning.cpp)", ['asan_fake_stack', 'asan_flags', 'asan_interceptors_memintrinsics', 'asan_report', 'asan_rtl', 'asan_stack', 'asan_thread'], ["asan_poisoning.cpp"]),
    ("asan_posix", "posix machinery (asan_posix.cpp)", ['asan_allocator', 'asan_fake_stack', 'asan_flags', 'asan_interceptors', 'asan_poisoning', 'asan_report', 'asan_rtl', 'asan_thread'], ["asan_posix.cpp"]),
    ("asan_premap_shadow", "shadow premapping (asan_premap_shadow.cpp)", [], ["asan_premap_shadow.cpp"]),
    ("asan_report", "report generation (asan_report.cpp)", ['asan_descriptions', 'asan_errors', 'asan_fake_stack', 'asan_flags', 'asan_poisoning', 'asan_rtl', 'asan_stats', 'asan_thread'], ["asan_report.cpp"]),
    ("asan_rtl", "runtime glue (asan_rtl.cpp)", ['asan_activation', 'asan_allocator', 'asan_fake_stack', 'asan_flags', 'asan_globals', 'asan_interceptors', 'asan_linux', 'asan_malloc_linux', 'asan_poisoning', 'asan_posix', 'asan_report', 'asan_shadow_setup', 'asan_stack', 'asan_stats', 'asan_suppressions', 'asan_thread'], ["asan_rtl.cpp"]),
    ("asan_shadow_setup", "shadow memory setup (asan_shadow_setup.cpp)", ['asan_flags', 'asan_linux', 'asan_rtl'], ["asan_shadow_setup.cpp"]),
    ("asan_stack", "stack poisoning (asan_stack.cpp)", ['asan_fake_stack', 'asan_rtl', 'asan_thread'], ["asan_stack.cpp"]),
    ("asan_stats", "statistics (asan_stats.cpp)", ['asan_allocator', 'asan_fake_stack', 'asan_interceptors_memintrinsics', 'asan_thread'], ["asan_stats.cpp"]),
    ("asan_suppressions", "suppressions (asan_suppressions.cpp)", ['asan_fake_stack', 'asan_flags'], ["asan_suppressions.cpp"]),
    ("asan_thread", "ASan thread state (asan_thread.cpp)", ['asan_allocator', 'asan_fake_stack', 'asan_flags', 'asan_interceptors_memintrinsics', 'asan_poisoning', 'asan_posix', 'asan_rtl', 'asan_stats'], ["asan_thread.cpp"]),
    ("asan_win", "win stubs (asan_win.cpp)", [], ["asan_win.cpp"]),
    ("asan_win_dynamic_runtime_thunk", "win runtime thunk (asan_win_dynamic_runtime_thunk.cpp)", [], ["asan_win_dynamic_runtime_thunk.cpp"]),
    ("asan_preinit", "preinit_array early init (asan_preinit.cpp -> libasan_preinit.o)", ['asan_rtl'], ["asan_preinit.cpp"]),
    ("asan_interceptors_vfork", "vfork interception (asan_interceptors_vfork.S, preprocessor-dispatched x86_64 inc.S)", ['asan_rtl'], ["asan_interceptors_vfork.S"]),
]

ASAN_EDGES = {
    "asan_activation": {"asan_allocator", "asan_fake_stack", "asan_poisoning", "asan_stack"},
    "asan_allocator": {"asan_fake_stack", "asan_flags", "asan_interceptors_memintrinsics", "asan_linux", "asan_poisoning", "asan_report", "asan_rtl", "asan_stack", "asan_stats", "asan_suppressions", "asan_thread"},
    "asan_debugging": {"asan_allocator", "asan_descriptions", "asan_fake_stack", "asan_report"},
    "asan_descriptions": {"asan_allocator", "asan_fake_stack", "asan_flags", "asan_globals", "asan_report", "asan_rtl", "asan_thread"},
    "asan_errors": {"asan_descriptions", "asan_fake_stack", "asan_flags", "asan_globals", "asan_poisoning", "asan_report", "asan_rtl", "asan_stack"},
    "asan_fake_stack": {"asan_flags", "asan_interceptors", "asan_interceptors_memintrinsics", "asan_linux", "asan_poisoning", "asan_rtl", "asan_thread"},
    "asan_flags": {"asan_fake_stack"},
    "asan_globals": {"asan_fake_stack", "asan_flags", "asan_interceptors_memintrinsics", "asan_linux", "asan_poisoning", "asan_report", "asan_rtl", "asan_stack", "asan_suppressions"},
    "asan_interceptors": {"asan_allocator", "asan_fake_stack", "asan_flags", "asan_globals", "asan_interceptors_memintrinsics", "asan_interceptors_vfork", "asan_linux", "asan_malloc_linux", "asan_poisoning", "asan_report", "asan_rtl", "asan_stack", "asan_suppressions", "asan_thread"},
    "asan_interceptors_memintrinsics": {"asan_fake_stack", "asan_poisoning", "asan_report", "asan_rtl", "asan_stack", "asan_suppressions"},
    "asan_interceptors_vfork": {"asan_rtl"},
    "asan_linux": {"asan_fake_stack", "asan_flags", "asan_rtl"},
    "asan_malloc_linux": {"asan_allocator", "asan_fake_stack", "asan_interceptors_memintrinsics", "asan_rtl", "asan_stack", "asan_stats"},
    "asan_memory_profile": {"asan_allocator", "asan_stats"},
    "asan_new_delete": {"asan_allocator", "asan_fake_stack", "asan_report", "asan_stack"},
    "asan_poisoning": {"asan_fake_stack", "asan_flags", "asan_interceptors_memintrinsics", "asan_report", "asan_rtl", "asan_stack", "asan_thread"},
    "asan_posix": {"asan_allocator", "asan_fake_stack", "asan_flags", "asan_interceptors", "asan_poisoning", "asan_report", "asan_rtl", "asan_thread"},
    "asan_preinit": {"asan_rtl"},
    "asan_report": {"asan_descriptions", "asan_errors", "asan_fake_stack", "asan_flags", "asan_poisoning", "asan_rtl", "asan_stats", "asan_thread"},
    "asan_rtl": {"asan_activation", "asan_allocator", "asan_fake_stack", "asan_flags", "asan_globals", "asan_interceptors", "asan_linux", "asan_malloc_linux", "asan_poisoning", "asan_posix", "asan_report", "asan_shadow_setup", "asan_stack", "asan_stats", "asan_suppressions", "asan_thread"},
    "asan_shadow_setup": {"asan_flags", "asan_linux", "asan_rtl"},
    "asan_stack": {"asan_fake_stack", "asan_rtl", "asan_thread"},
    "asan_stats": {"asan_allocator", "asan_fake_stack", "asan_interceptors_memintrinsics", "asan_thread"},
    "asan_suppressions": {"asan_fake_stack", "asan_flags"},
    "asan_thread": {"asan_allocator", "asan_fake_stack", "asan_flags", "asan_interceptors_memintrinsics", "asan_poisoning", "asan_posix", "asan_rtl", "asan_stats"},
}

ASAN_EXTERNAL = {
    "asan_activation": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_flag_parser", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_allocator": ["ports/gcc--gnu/liblsan-lsan_common_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator_checks", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_common_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_procmaps_common", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_debugging": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_descriptions": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_errors": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_fake_stack": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_flags": ["ports/gcc--gnu/liblsan-lsan_common", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_flag_parser", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_globals": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_common_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_interceptors": ["ports/gcc--gnu/liblsan-lsan_common", "ports/gcc--gnu/liblsan-lsan_common_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_dl", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_platform_limits_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_arg_retval", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_registry", "ports/gcc--gnu/sanitizer-common-sanitizer_tls_get_addr", "ports/gcc--gnu/sanitizer-interception-interception_linux"],
    "asan_interceptors_memintrinsics": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-interception-interception_linux"],
    "asan_linux": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_procmaps_common", "ports/gcc--gnu/sanitizer-common-sanitizer_procmaps_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_malloc_linux": ["ports/gcc--gnu/liblsan-lsan_common", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_memory_profile": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_new_delete": ["ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace"],
    "asan_poisoning": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_common_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_posix": ["ports/gcc--gnu/liblsan-lsan_common", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_report": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_rtl": ["ports/gcc--gnu/liblsan-lsan_common", "ports/gcc--gnu/liblsan-lsan_common_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_coverage_libcdep_new", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_shadow_setup": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_common_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_stack": ["ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep"],
    "asan_stats": ["ports/gcc--gnu/sanitizer-common-sanitizer_common_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_registry"],
    "asan_suppressions": ["ports/gcc--gnu/sanitizer-common-sanitizer_suppressions", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "asan_thread": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_common_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_arg_retval", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_history", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_registry", "ports/gcc--gnu/sanitizer-common-sanitizer_tls_get_addr"],
}

ASAN_HEADERS = [
    "libsanitizer/asan/asan_interface_internal.h", "libsanitizer/asan/asan_internal.h",
    "libsanitizer/asan/asan_flags.h", "libsanitizer/asan/asan_stack.h",
    "libsanitizer/asan/asan_allocator.h", "libsanitizer/include/sanitizer/asan_interface.h",
]


# --------------------------------------------------------------------- libubsan
# Oracle = libsanitizer/ubsan/Makefile.am (x86_64-linux): libubsan_la =
# ubsan_files = 10 TUs (ubsan_diag ubsan_flags ubsan_handlers ubsan_handlers_cxx
# ubsan_init ubsan_monitor ubsan_type_hash ubsan_type_hash_itanium
# ubsan_type_hash_win ubsan_value); handlers_cxx/type_hash/type_hash_itanium
# compile with -frtti override. LIBADD = sanitizer_common.la +
# interception.la + libbacktrace.la. Dir extras NOT wired in gcc 16.2 (the
# "standalone" ubsan runtime files): ubsan_diag_standalone/ubsan_init_standalone/
# ubsan_init_standalone_preinit/ubsan_signals_standalone/ubsan_win_runtime_thunk.
# nm-frozen edges (6/10 intra): mutual recursion ubsan_type_hash <->
# ubsan_type_hash_itanium; 8 units carry exact whole-port cross-family deps on
# sanitizer-common-*/sanitizer-interception-* atoms. Residual EXT = libc +
# C++ ABI typeinfo/dynamic_cast from libstdc++ (the -frtti units). The
# __ubsan_on_report monitor hook is the documented embedder override point.
UBSAN_MANIFEST = [
    "ubsan_diag.cpp",
    "ubsan_flags.cpp",
    "ubsan_handlers.cpp",
    "ubsan_handlers_cxx.cpp",
    "ubsan_init.cpp",
    "ubsan_monitor.cpp",
    "ubsan_type_hash.cpp",
    "ubsan_type_hash_itanium.cpp",
    "ubsan_type_hash_win.cpp",
    "ubsan_value.cpp",
]

UBSAN_UNITS = [
    ("ubsan_diag", "diagnostic reporting (ubsan_diag.cpp)", ['ubsan_flags', 'ubsan_init', 'ubsan_monitor', 'ubsan_value'], ["ubsan_diag.cpp"]),
    ("ubsan_flags", "UBSan flags (ubsan_flags.cpp)", [], ["ubsan_flags.cpp"]),
    ("ubsan_handlers", "UB handlers (ubsan_handlers.cpp)", ['ubsan_diag', 'ubsan_flags', 'ubsan_value'], ["ubsan_handlers.cpp"]),
    ("ubsan_handlers_cxx", "C++ UB handlers (ubsan_handlers_cxx.cpp, -frtti)", ['ubsan_diag', 'ubsan_handlers', 'ubsan_type_hash', 'ubsan_type_hash_itanium'], ["ubsan_handlers_cxx.cpp"]),
    ("ubsan_init", "UBSan init (ubsan_init.cpp)", ['ubsan_diag', 'ubsan_flags'], ["ubsan_init.cpp"]),
    ("ubsan_monitor", "report monitor (ubsan_monitor.cpp)", [], ["ubsan_monitor.cpp"]),
    ("ubsan_type_hash", "type hash (ubsan_type_hash.cpp, -frtti)", ['ubsan_type_hash_itanium'], ["ubsan_type_hash.cpp"]),
    ("ubsan_type_hash_itanium", "itanium type hash (ubsan_type_hash_itanium.cpp, -frtti)", ['ubsan_type_hash'], ["ubsan_type_hash_itanium.cpp"]),
    ("ubsan_type_hash_win", "win type hash stubs (ubsan_type_hash_win.cpp)", [], ["ubsan_type_hash_win.cpp"]),
    ("ubsan_value", "value descriptors (ubsan_value.cpp)", [], ["ubsan_value.cpp"]),
]

UBSAN_EDGES = {
    "ubsan_diag": {"ubsan_flags", "ubsan_init", "ubsan_monitor", "ubsan_value"},
    "ubsan_handlers": {"ubsan_diag", "ubsan_flags", "ubsan_value"},
    "ubsan_handlers_cxx": {"ubsan_diag", "ubsan_handlers", "ubsan_type_hash", "ubsan_type_hash_itanium"},
    "ubsan_init": {"ubsan_diag", "ubsan_flags"},
    "ubsan_type_hash": {"ubsan_type_hash_itanium"},
    "ubsan_type_hash_itanium": {"ubsan_type_hash"},
}

UBSAN_EXTERNAL = {
    "ubsan_diag": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_printer", "ports/gcc--gnu/sanitizer-common-sanitizer_suppressions", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "ubsan_flags": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_flag_parser", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_printf"],
    "ubsan_handlers": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "ubsan_handlers_cxx": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "ubsan_init": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_coverage_libcdep_new", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "ubsan_monitor": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "ubsan_type_hash_itanium": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep"],
    "ubsan_value": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
}

UBSAN_HEADERS = [
    "libsanitizer/ubsan/ubsan_diag.h", "libsanitizer/ubsan/ubsan_flags.h",
    "libsanitizer/ubsan/ubsan_handlers.h", "libsanitizer/ubsan/ubsan_init.h",
    "libsanitizer/ubsan/ubsan_monitor.h", "libsanitizer/ubsan/ubsan_type_hash.h",
    "libsanitizer/ubsan/ubsan_value.h",
]


# --------------------------------------------------------------------- libtsan
# Oracle = libsanitizer/tsan/Makefile.am (x86_64-linux, TSAN_SUPPORTED=yes):
# libtsan_la = tsan_files = 33 .cpp + tsan_preinit.cpp (installed
# libtsan_preinit.o early-init object) + tsan_rtl_amd64.S (selected via
# configure.tgt TSAN_TARGET_DEPENDENT_OBJECTS=tsan_rtl_amd64.lo on x86_64) =
# 35 TUs. LIBADD = sanitizer_common.la + interception.la +
# TSAN_TARGET_DEPENDENT_OBJECTS + libbacktrace.la. Dir extras NOT wired:
# tsan_interceptors_libdispatch/tsan_interceptors_mach_vm (mac-only) and the
# non-x86_64 tsan_rtl_*.S EXTRA sources. nm-frozen edges (31/35 intra): hub
# tsan_rtl(28)/tsan_mman(16)/tsan_rtl_access(13)/tsan_sync(10); 26 units carry
# exact whole-port cross-family deps on sanitizer-common-*/sanitizer-
# interception-* atoms. Residual EXT = libc/pthread only.
TSAN_MANIFEST = [
    "tsan_debugging.cpp",
    "tsan_external.cpp",
    "tsan_fd.cpp",
    "tsan_flags.cpp",
    "tsan_ignoreset.cpp",
    "tsan_interceptors_posix.cpp",
    "tsan_interceptors_mac.cpp",
    "tsan_interceptors_memintrinsics.cpp",
    "tsan_interface_ann.cpp",
    "tsan_interface_atomic.cpp",
    "tsan_interface.cpp",
    "tsan_interface_java.cpp",
    "tsan_malloc_mac.cpp",
    "tsan_md5.cpp",
    "tsan_mman.cpp",
    "tsan_mutexset.cpp",
    "tsan_new_delete.cpp",
    "tsan_platform_linux.cpp",
    "tsan_platform_mac.cpp",
    "tsan_platform_posix.cpp",
    "tsan_platform_windows.cpp",
    "tsan_report.cpp",
    "tsan_rtl.cpp",
    "tsan_rtl_access.cpp",
    "tsan_rtl_mutex.cpp",
    "tsan_rtl_proc.cpp",
    "tsan_rtl_report.cpp",
    "tsan_rtl_thread.cpp",
    "tsan_stack_trace.cpp",
    "tsan_suppressions.cpp",
    "tsan_symbolize.cpp",
    "tsan_sync.cpp",
    "tsan_vector_clock.cpp",
    "tsan_preinit.cpp",
    "tsan_rtl_amd64.S",
]

TSAN_UNITS = [
    ("tsan_debugging", "TSan debugging (tsan_debugging.cpp)", ['tsan_external', 'tsan_mman', 'tsan_rtl', 'tsan_rtl_report', 'tsan_sync'], ["tsan_debugging.cpp"]),
    ("tsan_external", "external annotations (tsan_external.cpp)", ['tsan_interceptors_posix', 'tsan_mman', 'tsan_rtl', 'tsan_rtl_access', 'tsan_sync'], ["tsan_external.cpp"]),
    ("tsan_fd", "fd tracking (tsan_fd.cpp)", ['tsan_mman', 'tsan_rtl', 'tsan_rtl_access', 'tsan_rtl_mutex'], ["tsan_fd.cpp"]),
    ("tsan_flags", "TSan flags (tsan_flags.cpp)", ['tsan_rtl'], ["tsan_flags.cpp"]),
    ("tsan_ignoreset", "ignore sets (tsan_ignoreset.cpp)", ['tsan_rtl'], ["tsan_ignoreset.cpp"]),
    ("tsan_interceptors_posix", "posix interceptors (tsan_interceptors_posix.cpp)", ['tsan_external', 'tsan_fd', 'tsan_interceptors_memintrinsics', 'tsan_mman', 'tsan_platform_linux', 'tsan_rtl', 'tsan_rtl_access', 'tsan_rtl_mutex', 'tsan_rtl_proc', 'tsan_rtl_report', 'tsan_rtl_thread', 'tsan_stack_trace', 'tsan_suppressions'], ["tsan_interceptors_posix.cpp"]),
    ("tsan_interceptors_mac", "mac interceptor stubs (tsan_interceptors_mac.cpp)", [], ["tsan_interceptors_mac.cpp"]),
    ("tsan_interceptors_memintrinsics", "memintrinsics interceptors (tsan_interceptors_memintrinsics.cpp)", ['tsan_interceptors_posix', 'tsan_rtl', 'tsan_rtl_access'], ["tsan_interceptors_memintrinsics.cpp"]),
    ("tsan_interface_ann", "annotation interface (tsan_interface_ann.cpp)", ['tsan_external', 'tsan_mman', 'tsan_mutexset', 'tsan_rtl', 'tsan_rtl_access', 'tsan_rtl_mutex', 'tsan_rtl_report', 'tsan_rtl_thread', 'tsan_stack_trace'], ["tsan_interface_ann.cpp"]),
    ("tsan_interface_atomic", "atomic interface (tsan_interface_atomic.cpp)", ['tsan_interceptors_posix', 'tsan_rtl', 'tsan_rtl_access', 'tsan_rtl_mutex', 'tsan_sync', 'tsan_vector_clock'], ["tsan_interface_atomic.cpp"]),
    ("tsan_interface", "main interface (tsan_interface.cpp)", ['tsan_rtl', 'tsan_rtl_access', 'tsan_rtl_mutex', 'tsan_rtl_thread'], ["tsan_interface.cpp"]),
    ("tsan_interface_java", "java interface (tsan_interface_java.cpp)", ['tsan_mman', 'tsan_rtl', 'tsan_rtl_access', 'tsan_rtl_mutex', 'tsan_sync'], ["tsan_interface_java.cpp"]),
    ("tsan_malloc_mac", "mac malloc stubs (tsan_malloc_mac.cpp)", [], ["tsan_malloc_mac.cpp"]),
    ("tsan_md5", "md5 for stack ids (tsan_md5.cpp)", ['tsan_rtl'], ["tsan_md5.cpp"]),
    ("tsan_mman", "TSan memory manager (tsan_mman.cpp)", ['tsan_external', 'tsan_rtl', 'tsan_rtl_access', 'tsan_rtl_proc', 'tsan_rtl_report', 'tsan_stack_trace', 'tsan_sync'], ["tsan_mman.cpp"]),
    ("tsan_mutexset", "mutex sets (tsan_mutexset.cpp)", ['tsan_mman', 'tsan_rtl'], ["tsan_mutexset.cpp"]),
    ("tsan_new_delete", "C++ new/delete interception (tsan_new_delete.cpp)", ['tsan_external', 'tsan_interceptors_posix', 'tsan_mman', 'tsan_rtl', 'tsan_stack_trace'], ["tsan_new_delete.cpp"]),
    ("tsan_platform_linux", "linux platform (tsan_platform_linux.cpp)", ['tsan_platform_posix', 'tsan_rtl', 'tsan_rtl_access', 'tsan_rtl_amd64', 'tsan_sync'], ["tsan_platform_linux.cpp"]),
    ("tsan_platform_mac", "mac platform stubs (tsan_platform_mac.cpp)", [], ["tsan_platform_mac.cpp"]),
    ("tsan_platform_posix", "posix platform (tsan_platform_posix.cpp)", ['tsan_platform_linux', 'tsan_rtl'], ["tsan_platform_posix.cpp"]),
    ("tsan_platform_windows", "windows platform stubs (tsan_platform_windows.cpp)", [], ["tsan_platform_windows.cpp"]),
    ("tsan_report", "race reporting (tsan_report.cpp)", ['tsan_external', 'tsan_rtl'], ["tsan_report.cpp"]),
    ("tsan_rtl", "TSan runtime glue (tsan_rtl.cpp)", ['tsan_flags', 'tsan_ignoreset', 'tsan_interceptors_posix', 'tsan_interface_ann', 'tsan_mman', 'tsan_mutexset', 'tsan_platform_linux', 'tsan_platform_posix', 'tsan_rtl_access', 'tsan_rtl_proc', 'tsan_rtl_report', 'tsan_rtl_thread', 'tsan_stack_trace', 'tsan_suppressions', 'tsan_symbolize', 'tsan_sync', 'tsan_vector_clock'], ["tsan_rtl.cpp"]),
    ("tsan_rtl_access", "memory access hooks (tsan_rtl_access.cpp)", ['tsan_rtl', 'tsan_rtl_report'], ["tsan_rtl_access.cpp"]),
    ("tsan_rtl_mutex", "mutex hooks (tsan_rtl_mutex.cpp)", ['tsan_external', 'tsan_mutexset', 'tsan_rtl', 'tsan_rtl_access', 'tsan_rtl_report', 'tsan_stack_trace', 'tsan_sync', 'tsan_vector_clock'], ["tsan_rtl_mutex.cpp"]),
    ("tsan_rtl_proc", "process hooks (tsan_rtl_proc.cpp)", ['tsan_mman', 'tsan_rtl', 'tsan_sync'], ["tsan_rtl_proc.cpp"]),
    ("tsan_rtl_report", "RTL reporting (tsan_rtl_report.cpp)", ['tsan_external', 'tsan_fd', 'tsan_interface_ann', 'tsan_interface_java', 'tsan_md5', 'tsan_mman', 'tsan_mutexset', 'tsan_report', 'tsan_rtl', 'tsan_stack_trace', 'tsan_suppressions', 'tsan_symbolize', 'tsan_sync'], ["tsan_rtl_report.cpp"]),
    ("tsan_rtl_thread", "thread hooks (tsan_rtl_thread.cpp)", ['tsan_ignoreset', 'tsan_interceptors_posix', 'tsan_mman', 'tsan_platform_linux', 'tsan_report', 'tsan_rtl', 'tsan_rtl_access', 'tsan_rtl_mutex', 'tsan_rtl_proc', 'tsan_rtl_report', 'tsan_vector_clock'], ["tsan_rtl_thread.cpp"]),
    ("tsan_stack_trace", "stack traces (tsan_stack_trace.cpp)", ['tsan_mman', 'tsan_rtl'], ["tsan_stack_trace.cpp"]),
    ("tsan_suppressions", "suppressions (tsan_suppressions.cpp)", ['tsan_rtl'], ["tsan_suppressions.cpp"]),
    ("tsan_symbolize", "symbolization (tsan_symbolize.cpp)", ['tsan_mman', 'tsan_rtl'], ["tsan_symbolize.cpp"]),
    ("tsan_sync", "sync primitives (tsan_sync.cpp)", ['tsan_mman', 'tsan_rtl', 'tsan_rtl_mutex'], ["tsan_sync.cpp"]),
    ("tsan_vector_clock", "vector clocks (tsan_vector_clock.cpp)", ['tsan_mman', 'tsan_rtl'], ["tsan_vector_clock.cpp"]),
    ("tsan_preinit", "preinit_array early init (tsan_preinit.cpp -> libtsan_preinit.o)", ['tsan_interface'], ["tsan_preinit.cpp"]),
    ("tsan_rtl_amd64", "x86_64 asm entry (tsan_rtl_amd64.S, TSAN_TARGET_DEPENDENT_OBJECTS)", ['tsan_interceptors_posix'], ["tsan_rtl_amd64.S"]),
]

TSAN_EDGES = {
    "tsan_debugging": {"tsan_external", "tsan_mman", "tsan_rtl", "tsan_rtl_report", "tsan_sync"},
    "tsan_external": {"tsan_interceptors_posix", "tsan_mman", "tsan_rtl", "tsan_rtl_access", "tsan_sync"},
    "tsan_fd": {"tsan_mman", "tsan_rtl", "tsan_rtl_access", "tsan_rtl_mutex"},
    "tsan_flags": {"tsan_rtl"},
    "tsan_ignoreset": {"tsan_rtl"},
    "tsan_interceptors_memintrinsics": {"tsan_interceptors_posix", "tsan_rtl", "tsan_rtl_access"},
    "tsan_interceptors_posix": {"tsan_external", "tsan_fd", "tsan_interceptors_memintrinsics", "tsan_mman", "tsan_platform_linux", "tsan_rtl", "tsan_rtl_access", "tsan_rtl_mutex", "tsan_rtl_proc", "tsan_rtl_report", "tsan_rtl_thread", "tsan_stack_trace", "tsan_suppressions"},
    "tsan_interface": {"tsan_rtl", "tsan_rtl_access", "tsan_rtl_mutex", "tsan_rtl_thread"},
    "tsan_interface_ann": {"tsan_external", "tsan_mman", "tsan_mutexset", "tsan_rtl", "tsan_rtl_access", "tsan_rtl_mutex", "tsan_rtl_report", "tsan_rtl_thread", "tsan_stack_trace"},
    "tsan_interface_atomic": {"tsan_interceptors_posix", "tsan_rtl", "tsan_rtl_access", "tsan_rtl_mutex", "tsan_sync", "tsan_vector_clock"},
    "tsan_interface_java": {"tsan_mman", "tsan_rtl", "tsan_rtl_access", "tsan_rtl_mutex", "tsan_sync"},
    "tsan_md5": {"tsan_rtl"},
    "tsan_mman": {"tsan_external", "tsan_rtl", "tsan_rtl_access", "tsan_rtl_proc", "tsan_rtl_report", "tsan_stack_trace", "tsan_sync"},
    "tsan_mutexset": {"tsan_mman", "tsan_rtl"},
    "tsan_new_delete": {"tsan_external", "tsan_interceptors_posix", "tsan_mman", "tsan_rtl", "tsan_stack_trace"},
    "tsan_platform_linux": {"tsan_platform_posix", "tsan_rtl", "tsan_rtl_access", "tsan_rtl_amd64", "tsan_sync"},
    "tsan_platform_posix": {"tsan_platform_linux", "tsan_rtl"},
    "tsan_preinit": {"tsan_interface"},
    "tsan_report": {"tsan_external", "tsan_rtl"},
    "tsan_rtl": {"tsan_flags", "tsan_ignoreset", "tsan_interceptors_posix", "tsan_interface_ann", "tsan_mman", "tsan_mutexset", "tsan_platform_linux", "tsan_platform_posix", "tsan_rtl_access", "tsan_rtl_proc", "tsan_rtl_report", "tsan_rtl_thread", "tsan_stack_trace", "tsan_suppressions", "tsan_symbolize", "tsan_sync", "tsan_vector_clock"},
    "tsan_rtl_access": {"tsan_rtl", "tsan_rtl_report"},
    "tsan_rtl_amd64": {"tsan_interceptors_posix"},
    "tsan_rtl_mutex": {"tsan_external", "tsan_mutexset", "tsan_rtl", "tsan_rtl_access", "tsan_rtl_report", "tsan_stack_trace", "tsan_sync", "tsan_vector_clock"},
    "tsan_rtl_proc": {"tsan_mman", "tsan_rtl", "tsan_sync"},
    "tsan_rtl_report": {"tsan_external", "tsan_fd", "tsan_interface_ann", "tsan_interface_java", "tsan_md5", "tsan_mman", "tsan_mutexset", "tsan_report", "tsan_rtl", "tsan_stack_trace", "tsan_suppressions", "tsan_symbolize", "tsan_sync"},
    "tsan_rtl_thread": {"tsan_ignoreset", "tsan_interceptors_posix", "tsan_mman", "tsan_platform_linux", "tsan_report", "tsan_rtl", "tsan_rtl_access", "tsan_rtl_mutex", "tsan_rtl_proc", "tsan_rtl_report", "tsan_vector_clock"},
    "tsan_stack_trace": {"tsan_mman", "tsan_rtl"},
    "tsan_suppressions": {"tsan_rtl"},
    "tsan_symbolize": {"tsan_mman", "tsan_rtl"},
    "tsan_sync": {"tsan_mman", "tsan_rtl", "tsan_rtl_mutex"},
    "tsan_vector_clock": {"tsan_mman", "tsan_rtl"},
}

TSAN_EXTERNAL = {
    "tsan_debugging": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_external": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_fd": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_flags": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_flag_parser", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_ignoreset": ["ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_interceptors_memintrinsics": ["ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-interception-interception_linux"],
    "tsan_interceptors_posix": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_dl", "ports/gcc--gnu/sanitizer-common-sanitizer_errno", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_libignore", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_platform_limits_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_suppressions", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_registry", "ports/gcc--gnu/sanitizer-common-sanitizer_tls_get_addr", "ports/gcc--gnu/sanitizer-interception-interception_linux"],
    "tsan_interface_ann": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_interface_atomic": ["ports/gcc--gnu/sanitizer-common-sanitizer_mutex"],
    "tsan_md5": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc"],
    "tsan_mman": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator_checks", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator_report", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_procmaps_common", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_mutexset": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_new_delete": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator_report"],
    "tsan_platform_linux": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_common_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_procmaps_common", "ports/gcc--gnu/sanitizer-common-sanitizer_procmaps_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_registry"],
    "tsan_platform_posix": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_procmaps_common", "ports/gcc--gnu/sanitizer-common-sanitizer_procmaps_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_report": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_printer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_rtl": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_common_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_deadlock_detector1", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_registry"],
    "tsan_rtl_access": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_rtl_mutex": ["ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_rtl_proc": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_rtl_report": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_registry"],
    "tsan_rtl_thread": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_registry"],
    "tsan_stack_trace": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep"],
    "tsan_suppressions": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_suppressions", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_symbolize": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "tsan_sync": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
}

TSAN_HEADERS = [
    "libsanitizer/tsan/tsan_interface_internal.h", "libsanitizer/tsan/tsan_rtl.h",
    "libsanitizer/tsan/tsan_flags.h", "libsanitizer/tsan/tsan_mman.h",
    "libsanitizer/tsan/tsan_sync.h", "libsanitizer/include/sanitizer/tsan_interface.h",
]


# ------------------------------------------------------------------- libhwasan
# Oracle = libsanitizer/hwasan/Makefile.am (x86_64-linux, HWASAN_SUPPORTED=yes
# per configure.tgt - gcc 16.2 DOES build libhwasan on x86_64-linux): hwasan_files
# = 16 .cpp + 4 .S (interceptors_vfork, setjmp_aarch64, setjmp_x86_64,
# tag_mismatch_aarch64 - all four listed regardless of arch; the aarch64 ones
# assemble to nothing under #if guards on x86_64) + hwasan_preinit.cpp
# (installed libhwasan_preinit.o) = 21 TUs. hwasan_flags.inc is an include
# fragment, not a TU. LIBADD = sanitizer_common.la + lsan libsanitizer_lsan.la +
# interception.la + libbacktrace.la. nm-frozen edges (14/21 intra): hubs
# hwasan(10)/hwasan_linux(7)/hwasan_allocator(6); 11 units carry exact whole-port
# cross-family deps on sanitizer-common-*/sanitizer-interception-*/liblsan-*
# atoms. Embedder hook __hwasan_default_options documented consumer contract.
HWASAN_MANIFEST = [
    "hwasan_allocation_functions.cpp",
    "hwasan_allocator.cpp",
    "hwasan.cpp",
    "hwasan_dynamic_shadow.cpp",
    "hwasan_exceptions.cpp",
    "hwasan_fuchsia.cpp",
    "hwasan_globals.cpp",
    "hwasan_interceptors.cpp",
    "hwasan_linux.cpp",
    "hwasan_memintrinsics.cpp",
    "hwasan_new_delete.cpp",
    "hwasan_poisoning.cpp",
    "hwasan_report.cpp",
    "hwasan_thread.cpp",
    "hwasan_thread_list.cpp",
    "hwasan_type_test.cpp",
    "hwasan_preinit.cpp",
    "hwasan_interceptors_vfork.S",
    "hwasan_setjmp_aarch64.S",
    "hwasan_setjmp_x86_64.S",
    "hwasan_tag_mismatch_aarch64.S",
]

HWASAN_UNITS = [
    ("hwasan_allocation_functions", "hwasan allocation functions (hwasan_allocation_functions.cpp)", ['hwasan', 'hwasan_allocator'], ["hwasan_allocation_functions.cpp"]),
    ("hwasan_allocator", "hwasan allocator (hwasan_allocator.cpp)", ['hwasan', 'hwasan_linux', 'hwasan_poisoning', 'hwasan_report', 'hwasan_thread'], ["hwasan_allocator.cpp"]),
    ("hwasan", "hwasan runtime glue (hwasan.cpp)", ['hwasan_allocator', 'hwasan_dynamic_shadow', 'hwasan_globals', 'hwasan_interceptors', 'hwasan_linux', 'hwasan_poisoning', 'hwasan_report', 'hwasan_thread', 'hwasan_thread_list'], ["hwasan.cpp"]),
    ("hwasan_dynamic_shadow", "dynamic shadow (hwasan_dynamic_shadow.cpp)", ['hwasan_linux'], ["hwasan_dynamic_shadow.cpp"]),
    ("hwasan_exceptions", "exception handling (hwasan_exceptions.cpp)", ['hwasan_poisoning'], ["hwasan_exceptions.cpp"]),
    ("hwasan_fuchsia", "fuchsia platform stubs (hwasan_fuchsia.cpp, wired in SOURCES)", [], ["hwasan_fuchsia.cpp"]),
    ("hwasan_globals", "global registration (hwasan_globals.cpp)", [], ["hwasan_globals.cpp"]),
    ("hwasan_interceptors", "libc interceptors (hwasan_interceptors.cpp)", ['hwasan', 'hwasan_interceptors_vfork', 'hwasan_linux', 'hwasan_thread', 'hwasan_thread_list'], ["hwasan_interceptors.cpp"]),
    ("hwasan_linux", "linux specifics (hwasan_linux.cpp)", ['hwasan', 'hwasan_allocator', 'hwasan_dynamic_shadow', 'hwasan_thread', 'hwasan_thread_list'], ["hwasan_linux.cpp"]),
    ("hwasan_memintrinsics", "memintrinsics interceptors (hwasan_memintrinsics.cpp)", ['hwasan', 'hwasan_interceptors'], ["hwasan_memintrinsics.cpp"]),
    ("hwasan_new_delete", "C++ new/delete interception (hwasan_new_delete.cpp)", ['hwasan', 'hwasan_allocator'], ["hwasan_new_delete.cpp"]),
    ("hwasan_poisoning", "poisoning API (hwasan_poisoning.cpp)", ['hwasan_linux'], ["hwasan_poisoning.cpp"]),
    ("hwasan_report", "report generation (hwasan_report.cpp)", ['hwasan', 'hwasan_allocator', 'hwasan_globals', 'hwasan_interceptors', 'hwasan_linux', 'hwasan_thread', 'hwasan_thread_list'], ["hwasan_report.cpp"]),
    ("hwasan_thread", "hwasan thread state (hwasan_thread.cpp)", ['hwasan', 'hwasan_allocator', 'hwasan_linux', 'hwasan_poisoning', 'hwasan_thread_list'], ["hwasan_thread.cpp"]),
    ("hwasan_thread_list", "thread list (hwasan_thread_list.cpp)", ['hwasan'], ["hwasan_thread_list.cpp"]),
    ("hwasan_type_test", "ABI type check (hwasan_type_test.cpp)", [], ["hwasan_type_test.cpp"]),
    ("hwasan_preinit", "preinit_array early init (hwasan_preinit.cpp -> libhwasan_preinit.o)", ['hwasan'], ["hwasan_preinit.cpp"]),
    ("hwasan_interceptors_vfork", "vfork interception (hwasan_interceptors_vfork.S, needs -DHWASAN_WITH_INTERCEPTORS)", ['hwasan'], ["hwasan_interceptors_vfork.S"]),
    ("hwasan_setjmp_aarch64", "setjmp tags aarch64 (hwasan_setjmp_aarch64.S)", [], ["hwasan_setjmp_aarch64.S"]),
    ("hwasan_setjmp_x86_64", "setjmp tags x86_64 (hwasan_setjmp_x86_64.S)", ['hwasan_interceptors'], ["hwasan_setjmp_x86_64.S"]),
    ("hwasan_tag_mismatch_aarch64", "tag mismatch aarch64 (hwasan_tag_mismatch_aarch64.S)", [], ["hwasan_tag_mismatch_aarch64.S"]),
]

HWASAN_EDGES = {
    "hwasan": {"hwasan_allocator", "hwasan_dynamic_shadow", "hwasan_globals", "hwasan_interceptors", "hwasan_linux", "hwasan_poisoning", "hwasan_report", "hwasan_thread", "hwasan_thread_list"},
    "hwasan_allocation_functions": {"hwasan", "hwasan_allocator"},
    "hwasan_allocator": {"hwasan", "hwasan_linux", "hwasan_poisoning", "hwasan_report", "hwasan_thread"},
    "hwasan_dynamic_shadow": {"hwasan_linux"},
    "hwasan_exceptions": {"hwasan_poisoning"},
    "hwasan_interceptors": {"hwasan", "hwasan_interceptors_vfork", "hwasan_linux", "hwasan_thread", "hwasan_thread_list"},
    "hwasan_interceptors_vfork": {"hwasan"},
    "hwasan_linux": {"hwasan", "hwasan_allocator", "hwasan_dynamic_shadow", "hwasan_thread", "hwasan_thread_list"},
    "hwasan_memintrinsics": {"hwasan", "hwasan_interceptors"},
    "hwasan_new_delete": {"hwasan", "hwasan_allocator"},
    "hwasan_poisoning": {"hwasan_linux"},
    "hwasan_preinit": {"hwasan"},
    "hwasan_report": {"hwasan", "hwasan_allocator", "hwasan_globals", "hwasan_interceptors", "hwasan_linux", "hwasan_thread", "hwasan_thread_list"},
    "hwasan_setjmp_x86_64": {"hwasan_interceptors"},
    "hwasan_thread": {"hwasan", "hwasan_allocator", "hwasan_linux", "hwasan_poisoning", "hwasan_thread_list"},
    "hwasan_thread_list": {"hwasan"},
}

HWASAN_EXTERNAL = {
    "hwasan": ["ports/gcc--gnu/liblsan-lsan_common", "ports/gcc--gnu/liblsan-lsan_common_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_common_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_coverage_libcdep_new", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flag_parser", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "hwasan_allocation_functions": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "hwasan_allocator": ["ports/gcc--gnu/liblsan-lsan_common_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator_checks", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator_report", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_common_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "hwasan_dynamic_shadow": ["ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_posix"],
    "hwasan_globals": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "hwasan_interceptors": ["ports/gcc--gnu/liblsan-lsan_common", "ports/gcc--gnu/liblsan-lsan_common_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_allocator", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_platform_limits_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_arg_retval", "ports/gcc--gnu/sanitizer-interception-interception_linux"],
    "hwasan_linux": ["ports/gcc--gnu/liblsan-lsan_common", "ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_common_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "hwasan_new_delete": ["ports/gcc--gnu/sanitizer-common-sanitizer_allocator_report", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace"],
    "hwasan_report": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_flags", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_linux_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_posix_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_stackdepot", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_stacktrace_printer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_libcdep", "ports/gcc--gnu/sanitizer-common-sanitizer_symbolizer_report", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
    "hwasan_thread": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_mutex", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination", "ports/gcc--gnu/sanitizer-common-sanitizer_thread_arg_retval", "ports/gcc--gnu/sanitizer-common-sanitizer_tls_get_addr"],
    "hwasan_thread_list": ["ports/gcc--gnu/sanitizer-common-sanitizer_common", "ports/gcc--gnu/sanitizer-common-sanitizer_file", "ports/gcc--gnu/sanitizer-common-sanitizer_libc", "ports/gcc--gnu/sanitizer-common-sanitizer_linux", "ports/gcc--gnu/sanitizer-common-sanitizer_posix", "ports/gcc--gnu/sanitizer-common-sanitizer_printf", "ports/gcc--gnu/sanitizer-common-sanitizer_termination"],
}

HWASAN_HEADERS = [
    "libsanitizer/hwasan/hwasan_interface_internal.h", "libsanitizer/hwasan/hwasan.h",
    "libsanitizer/hwasan/hwasan_flags.h", "libsanitizer/hwasan/hwasan_allocator.h",
    "libsanitizer/hwasan/hwasan_thread.h", "libsanitizer/include/sanitizer/hwasan_interface.h",
]


# -------------------------------------------------------- libsanitizer-backtrace
# Oracle = libsanitizer/libbacktrace/Makefile.am (x86_64-linux): noinst_LTLIBRARIES
# = libsanitizer_libbacktrace.la = ../../libbacktrace/{backtrace.h,atomic.c,
# dwarf.c,fileline.c,internal.h,posix.c,sort.c,state.c} + ../../libiberty/
# cp-demangle.c + bridge.cc + configure-selected FORMAT_FILE=elf.c /
# VIEW_FILE=mmapio.c / ALLOC_FILE=mmap.c = 11 TUs (backtrace.h/internal.h are
# headers). Every source is compiled with -include libbacktrace/backtrace-
# rename.h: 44 defines renaming the whole surface to __asan_* (__asan_backtrace_
# create_state, __asan_cplus_demangle_*, ...) - the sanitizer's PRIVATE rebuild,
# distinct from the public libbacktrace.a port. bridge.cc adds __asan_internal_*
# forwarding to __sanitizer::internal_* (cross-family edge -> sanitizer-common-
# sanitizer_libc). nm-frozen edges (6/11 intra): elf hub 7; residual libc only.
SANBACK_MANIFEST = [
    "atomic.c",
    "dwarf.c",
    "fileline.c",
    "posix.c",
    "sort.c",
    "state.c",
    "elf.c",
    "mmapio.c",
    "mmap.c",
    "cp-demangle.c",
    "bridge.cc",
]

SANBACK_UNITS = [
    ("atomic", "atomic ops (libbacktrace/atomic.c, renamed __asan_*)", [], ["atomic.c"]),
    ("dwarf", "DWARF reader (libbacktrace/dwarf.c, renamed __asan_*)", ['bridge', 'mmap', 'sort'], ["dwarf.c"]),
    ("fileline", "file/line lookup (libbacktrace/fileline.c, renamed __asan_*)", ['elf', 'posix'], ["fileline.c"]),
    ("posix", "posix file ops (libbacktrace/posix.c, renamed __asan_*)", [], ["posix.c"]),
    ("sort", "qsort wrapper (libbacktrace/sort.c, renamed __asan_*)", [], ["sort.c"]),
    ("state", "backtrace state (libbacktrace/state.c, renamed __asan_backtrace_create_state)", ['bridge', 'mmap'], ["state.c"]),
    ("elf", "ELF reader FORMAT_FILE=elf.c (renamed __asan_*)", ['bridge', 'dwarf', 'fileline', 'mmap', 'mmapio', 'posix', 'sort'], ["elf.c"]),
    ("mmapio", "mmap view VIEW_FILE=mmapio.c (renamed __asan_*)", [], ["mmapio.c"]),
    ("mmap", "mmap allocator ALLOC_FILE=mmap.c (renamed __asan_*)", ['bridge'], ["mmap.c"]),
    ("cp-demangle", "libiberty demangler (libiberty/cp-demangle.c, renamed __asan_cplus_demangle_*)", ['bridge'], ["cp-demangle.c"]),
    ("bridge", "extern C bridge (bridge.cc: __asan_internal_* -> __sanitizer::internal_*)", [], ["bridge.cc"]),
]

SANBACK_EDGES = {
    "cp-demangle": {"bridge"},
    "dwarf": {"bridge", "mmap", "sort"},
    "elf": {"bridge", "dwarf", "fileline", "mmap", "mmapio", "posix", "sort"},
    "fileline": {"elf", "posix"},
    "mmap": {"bridge"},
    "state": {"bridge", "mmap"},
}

SANBACK_EXTERNAL = {
    "bridge": ["ports/gcc--gnu/sanitizer-common-sanitizer_libc"],
}

SANBACK_HEADERS = [
    "libsanitizer/libbacktrace/backtrace-rename.h", "libbacktrace/backtrace.h",
    "libsanitizer/libbacktrace/bridge.cc", "libbacktrace/internal.h",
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
    "libquadmath": {
        "units": QUAD_UNITS,
        "manifest": QUAD_MANIFEST,
        "edges": QUAD_EDGES,
        "assembly": [n for n, _d, _dep, _t in QUAD_UNITS],
        "contract_lib": "quadmath",
        "assembly_libs": ["quadmath"],
        "assembly_virtual_files": ["lib/libquadmath.so.0"],   # preserved consumer contract
        "headers": QUAD_HEADERS,
        "include_subdirs": [],
        "external": QUAD_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU quad-precision math library (libquadmath)",
        "manifest_note": "libquadmath/Makefile.am real construction: single libquadmath.la, 114 TUs = math/*.c (95) + printf/*.c (16) + strtod/*.c (3); strtod/strtod_l.c is an #include template not a TU; -I ../include (gcc include dir); config.h needs USE_LOCALECONV (USE_NL_LANGINFO/USE_I18N_NUMBER_H paths need langinfo.h/i18n machinery - off); -std=gnu11 __float128; split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "libgomp": {
        "units": GOMP_UNITS,
        "manifest": GOMP_MANIFEST,
        "edges": GOMP_EDGES,
        "assembly": [n for n, _d, _dep, _t in GOMP_UNITS],
        "contract_lib": "gomp",
        "assembly_libs": ["gomp"],
        "assembly_virtual_files": ["lib/libgomp.so.1"],   # preserved consumer contract
        "headers": GOMP_HEADERS,
        "include_subdirs": ["include"],
        "external": GOMP_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU OpenMP runtime library (libgomp)",
        "manifest_note": "libgomp/Makefile.am real construction (x86_64-linux, config_path=linux/x86 linux posix): 48 TUs = 39 top-level + 8 config/linux/{lock,mutex,proc,sem,bar,ptrlock,affinity,allocator} + config/posix/time (vpath; linux wins over top lock.c); taskloop.c=include template, basic-allocator.c=device-only; USE_FORTRAN openacc.f90=boundary (no gfortran); build face needs -I include + generated omp.h (40/8, 56/8) + libgomp_f.h (internal lock sizes 4/4, 16/8, 4/4, 8/4) + LIBGOMP_USE_PTHREADS/VERSION/OFFLOAD_PLUGINS config defines; split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "sanitizer-common": {
        "units": SANCOMMON_UNITS,
        "manifest": SANCOMMON_MANIFEST,
        "edges": SANCOMMON_EDGES,
        "assembly": [n for n, _d, _dep, _t in SANCOMMON_UNITS],
        "contract_lib": "san_common",
        "assembly_libs": ["san_common"],
        "assembly_virtual_files": ["lib/libsanitizer_common.a"],   # preserved consumer contract
        "headers": SANCOMMON_HEADERS,
        "include_subdirs": [],
        "external": SANCOMMON_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU sanitizer common support library (libsanitizer_common)",
        "manifest_note": "libsanitizer/sanitizer_common/Makefile.am real construction (gcc 16.2): libsanitizer_common.la = sanitizer_common_files, 63 TUs one flat list (platform selection internal #if guards); 16 dir extras (chained_origin_depot/common_nolibc/type_traits/fuchsia*/win_thunk) NOT wired in this gcc version; SANITIZER_COMMON_TARGET_DEPENDENT_OBJECTS empty on x86_64-linux; flags -std=gnu++17 -fPIC -fno-exceptions -fno-rtti -fvisibility=hidden + LIBBACKTRACE face (-DSANITIZER_LIBBACKTRACE -DSANITIZER_CP_DEMANGLE -include backtrace-rename.h); split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "sanitizer-interception": {
        "units": SANINTC_UNITS,
        "manifest": SANINTC_MANIFEST,
        "edges": SANINTC_EDGES,
        "assembly": [n for n, _d, _dep, _t in SANINTC_UNITS],
        "contract_lib": "san_intc",
        "assembly_libs": ["san_intc"],
        "assembly_virtual_files": ["lib/libsanitizer_interception.a"],   # preserved consumer contract
        "headers": SANINTC_HEADERS,
        "include_subdirs": [],
        "external": SANINTC_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU sanitizer interception library (libsanitizer_interception)",
        "manifest_note": "libsanitizer/interception/Makefile.am real construction: libinterception.la = 4 TUs (interception_linux/mac/win/type_test, platform selection internal #if guards); linux unit defines InterceptFunction x2 overloads (GOT/PLT patching entry); zero intra and cross-family nm edges; split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "liblsan": {
        "units": LSAN_UNITS,
        "manifest": LSAN_MANIFEST,
        "edges": LSAN_EDGES,
        "assembly": [n for n, _d, _dep, _t in LSAN_UNITS],
        "contract_lib": "lsan",
        "assembly_libs": ["lsan"],
        "assembly_virtual_files": ["lib/liblsan.so.0"],   # preserved consumer contract
        "headers": LSAN_HEADERS,
        "include_subdirs": [],
        "external": LSAN_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU leak sanitizer runtime library (liblsan)",
        "manifest_note": "libsanitizer/lsan/Makefile.am real construction (x86_64-linux, LSAN_SUPPORTED=yes): liblsan_la = 11 TUs + lsan_preinit.cpp (installed liblsan_preinit.o early-init object) = 12 TUs; LIBADD = sanitizer_common.la + interception.la + libbacktrace.la; dir extras (fuchsia) not wired; cross-family nm edges recorded as exact whole-port consume deps on sanitizer-common-*/sanitizer-interception-* atoms; split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "libasan": {
        "units": ASAN_UNITS,
        "manifest": ASAN_MANIFEST,
        "edges": ASAN_EDGES,
        "assembly": [n for n, _d, _dep, _t in ASAN_UNITS],
        "contract_lib": "asan",
        "assembly_libs": ["asan"],
        "assembly_virtual_files": ["lib/libasan.so.8"],   # preserved consumer contract
        "headers": ASAN_HEADERS,
        "include_subdirs": [],
        "external": ASAN_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU address sanitizer runtime library (libasan)",
        "manifest_note": "libsanitizer/asan/Makefile.am real construction (x86_64-linux): libasan_la = 29 .cpp + asan_interceptors_vfork.S + asan_preinit.cpp (installed libasan_preinit.o) = 31 TUs; LIBADD = sanitizer_common.la + lsan libsanitizer_lsan.la + interception.la + libbacktrace.la; asan_rtl_x86_64.S and six other extras NOT wired in gcc 16.2; cross-family deps = exact whole-port edges to sanitizer-common-*/liblsan-*/sanitizer-interception-* atoms; split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "libubsan": {
        "units": UBSAN_UNITS,
        "manifest": UBSAN_MANIFEST,
        "edges": UBSAN_EDGES,
        "assembly": [n for n, _d, _dep, _t in UBSAN_UNITS],
        "contract_lib": "ubsan",
        "assembly_libs": ["ubsan"],
        "assembly_virtual_files": ["lib/libubsan.so.1"],   # preserved consumer contract
        "headers": UBSAN_HEADERS,
        "include_subdirs": [],
        "external": UBSAN_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU undefined-behavior sanitizer runtime library (libubsan)",
        "manifest_note": "libsanitizer/ubsan/Makefile.am real construction (x86_64-linux): libubsan_la = 10 TUs (handlers_cxx/type_hash/type_hash_itanium with -frtti override); LIBADD = sanitizer_common.la + interception.la + libbacktrace.la; standalone runtime files NOT wired in gcc 16.2; cross-family deps = exact whole-port edges to sanitizer-common-*/sanitizer-interception-* atoms; type_hash <-> type_hash_itanium mutual recursion; split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "libtsan": {
        "units": TSAN_UNITS,
        "manifest": TSAN_MANIFEST,
        "edges": TSAN_EDGES,
        "assembly": [n for n, _d, _dep, _t in TSAN_UNITS],
        "contract_lib": "tsan",
        "assembly_libs": ["tsan"],
        "assembly_virtual_files": ["lib/libtsan.so.2"],   # preserved consumer contract
        "headers": TSAN_HEADERS,
        "include_subdirs": [],
        "external": TSAN_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU thread sanitizer runtime library (libtsan)",
        "manifest_note": "libsanitizer/tsan/Makefile.am real construction (x86_64-linux, TSAN_SUPPORTED=yes): libtsan_la = 33 .cpp + tsan_preinit.cpp (installed libtsan_preinit.o) + tsan_rtl_amd64.S (TSAN_TARGET_DEPENDENT_OBJECTS) = 35 TUs; LIBADD = sanitizer_common.la + interception.la + target object + libbacktrace.la; mac-only interceptors and non-x86_64 tsan_rtl_*.S not wired; cross-family deps = exact whole-port edges to sanitizer-common-*/sanitizer-interception-* atoms; split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "libhwasan": {
        "units": HWASAN_UNITS,
        "manifest": HWASAN_MANIFEST,
        "edges": HWASAN_EDGES,
        "assembly": [n for n, _d, _dep, _t in HWASAN_UNITS],
        "contract_lib": "hwasan",
        "assembly_libs": ["hwasan"],
        "assembly_virtual_files": ["lib/libhwasan.so.0"],   # preserved consumer contract
        "headers": HWASAN_HEADERS,
        "include_subdirs": [],
        "external": HWASAN_EXTERNAL,
        "external_family": "libiberty",
        "desc": "GNU hardware-assisted address sanitizer runtime library (libhwasan)",
        "manifest_note": "libsanitizer/hwasan/Makefile.am real construction (x86_64-linux, HWASAN_SUPPORTED=yes - gcc 16.2 builds it on x86_64): 16 .cpp + 4 .S (all arch files listed; aarch64 ones guard out) + hwasan_preinit.cpp = 21 TUs; hwasan_flags.inc = include fragment; LIBADD = sanitizer_common.la + lsan common + interception.la + libbacktrace.la; cross-family deps = exact whole-port edges; __hwasan_default_options = documented embedder hook; split per G1 unit by tools/verify/gen_subpkg_split.py",
    },
    "libsanitizer-backtrace": {
        "units": SANBACK_UNITS,
        "manifest": SANBACK_MANIFEST,
        "edges": SANBACK_EDGES,
        "assembly": [n for n, _d, _dep, _t in SANBACK_UNITS],
        "contract_lib": "sanitizer_backtrace",
        "assembly_libs": ["sanitizer_backtrace"],
        "assembly_virtual_files": ["lib/libsanitizer_backtrace.a"],   # preserved consumer contract
        "headers": SANBACK_HEADERS,
        "include_subdirs": [],
        "external": SANBACK_EXTERNAL,
        "external_family": "libiberty",
        "desc": "sanitizer private backtrace library (libbacktrace rebuilt with __asan_* renamed symbols)",
        "manifest_note": "libsanitizer/libbacktrace/Makefile.am real construction (x86_64-linux): 8 libbacktrace .c sources + libiberty cp-demangle.c + bridge.cc + configure-selected elf.c/mmapio.c/mmap.c = 11 TUs, ALL compiled -include backtrace-rename.h (44 defines -> __asan_* private namespace); bridge.cc __asan_internal_* forwards to __sanitizer::internal_* = exact whole-port cross-family edge -> sanitizer-common-sanitizer_libc; private rebuild distinct from public libbacktrace.a; split per G1 unit by tools/verify/gen_subpkg_split.py",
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
               "libobjc": "  libssp:", "libatomic": "  libquadmath:", "libitm": "  libobjc:", "libquadmath": "  libgfortran:", "libgomp": "  libatomic:", "sanitizer-common": "  sanitizer-interception:", "sanitizer-interception": "  libasan:", "liblsan": "  libhwasan:", "libasan": "  libubsan:", "libubsan": "  libtsan:", "libtsan": "  liblsan:", "libhwasan": "  libgo:", "libsanitizer-backtrace": "  gcc-ginclude:"}[pkg]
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
