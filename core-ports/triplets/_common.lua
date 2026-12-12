-- Shared helper for per-triplet plugin ports under `core-ports/triplets/<name>/`.
--
-- Each triplet lives in its own directory (`core-ports/triplets/<name>/`):
--   * features.yaml : declarative metadata (`description`, `target`, `abi`, `facts`)
--   * build.lua     : installs the triplet plugin port into the store
--   * triplet.lua   : implements the triplet (`preset`, `probe`, `cmake_defines`,
--                     `autotools_args`, etc.), reusing or overriding this helper.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local json = require("gcpkg.json")

local M = {}

local HEADER_TMPL = [==[
#if defined(__has_include)
#if __has_include(<%s>)
  printf("header:%s=1\n");
#else
  printf("header:%s=0\n");
#endif
#else
  printf("header:%s=0\n");
#endif
]==]

local MEMBER_TMPL = [==[
#if defined(__has_include)
#if __has_include(<%s>)
  printf("member:%s %s=%%d\n", (int)(sizeof(((%s *)0)->%s) > 0));
#else
  printf("member:%s %s=0\n");
#endif
#endif
]==]

local STRUCT_TYPE_TMPL = [==[
#if defined(__has_include)
#if __has_include(<locale.h>)
  printf("type:%s=%%zu\n", sizeof(struct %s));
#endif
#endif
]==]

local GUARDED_TYPE_TMPL = [==[
#if defined(__has_include)
#if __has_include(<%s>)
  printf("type:%s=%%zu\n", sizeof(%s));
#endif
#endif
]==]

local MACRO_TMPL = [==[
#ifdef %s
  printf("macro:%s=1\n");
#else
  printf("macro:%s=0\n");
#endif
]==]

local TYPE_TMPL = [==[
  printf("type:%s=%%zu\n", sizeof(%s));
]==]

local TYPE_MSVC_TMPL = [==[
#ifdef _MSC_VER
  printf("type:%s=%%zu\n", sizeof(%s));
#else
  printf("type:%s=\n");
#endif
]==]

local PROLOG = [==[
#define _GNU_SOURCE
#include <stdio.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <sys/types.h>
#include <wchar.h>
#if defined(__has_include)
#if __has_include(<dlfcn.h>)
#include <dlfcn.h>
#define GCPKG_HAS_DLFCN 1
#endif
#if __has_include(<langinfo.h>)
#include <langinfo.h>
#endif
#endif
#include <math.h>
#include <float.h>
#include <limits.h>
#include <locale.h>
#include <inttypes.h>
#include <fcntl.h>
#if defined(__has_include)
#if __has_include(<unistd.h>)
#include <unistd.h>
#define GCPKG_HAS_UNISTD 1
#endif
#endif
#if defined(__has_include)
#if __has_include(<sys/stat.h>)
#include <sys/stat.h>
#endif
#if __has_include(<sys/resource.h>)
#include <sys/resource.h>
#endif
#if __has_include(<dirent.h>)
#include <dirent.h>
#define GCPKG_HAS_DIR 1
#elif __has_include(<sys/dirent.h>)
#include <sys/dirent.h>
#define GCPKG_HAS_DIR 1
#endif
#if __has_include(<pthread.h>)
#include <pthread.h>
#endif
#if __has_include(<sys/socket.h>)
#include <sys/socket.h>
#endif
#if __has_include(<sys/un.h>)
#include <sys/un.h>
#endif
#if __has_include(<netinet/in.h>)
#include <netinet/in.h>
#endif
#if __has_include(<netdb.h>)
#include <netdb.h>
#endif
#if __has_include(<sys/select.h>)
#include <sys/select.h>
#endif
#if defined(__linux__)
#if __has_include(<features.h>)
#include <features.h>
#endif
#if __has_include(<linux/fiemap.h>)
#include <linux/fiemap.h>
#endif
#if __has_include(<linux/blkzoned.h>)
#include <linux/blkzoned.h>
#endif
#if __has_include(<ext2fs/ext2_fs.h>)
#include <ext2fs/ext2_fs.h>
#endif
#endif
#endif
#define GCPKG_STR2(x) #x
#define GCPKG_STR(x) GCPKG_STR2(x)
static const char *gcpkg_funcs[] = {]==]

local EPILOG = [==[
NULL};
int main(void) {
  unsigned int one = 1;
  int i;
  printf("byte_order=%s\n", (*(unsigned char *)&one) ? "little" : "big");
  printf("pointer_size=%zu\n", sizeof(void *));
#if defined(__x86_64__) || defined(_M_X64)
  printf("arch=x86_64\n");
#elif defined(__aarch64__) || defined(_M_ARM64)
  printf("arch=aarch64\n");
#elif defined(__i386__) || defined(_M_IX86)
  printf("arch=x86\n");
#elif defined(__arm__) || defined(_M_ARM)
  printf("arch=arm\n");
#elif defined(__riscv)
#if defined(__riscv_xlen) && __riscv_xlen == 64
  printf("arch=riscv64\n");
#else
  printf("arch=riscv32\n");
#endif
#elif defined(__powerpc64__)
  printf("arch=ppc64\n");
#else
  printf("arch=unknown\n");
#endif
#if defined(__linux__)
  printf("os=linux\n");
#elif defined(__APPLE__)
  printf("os=darwin\n");
#elif defined(_WIN32)
  printf("os=windows\n");
#elif defined(__FreeBSD__)
  printf("os=freebsd\n");
#else
  printf("os=unknown\n");
#endif
#if defined(__clang__)
  printf("compiler_id=clang\n");
#elif defined(__GNUC__)
  printf("compiler_id=gcc\n");
#elif defined(_MSC_VER)
  printf("compiler_id=msvc\n");
#else
  printf("compiler_id=unknown\n");
#endif
#ifdef GCPKG_HAS_DLFCN
  if (dlsym(RTLD_DEFAULT, "printf") != NULL) {
    for (i = 0; gcpkg_funcs[i]; i++)
      printf("func:%s=%d\n", gcpkg_funcs[i],
             dlsym(RTLD_DEFAULT, gcpkg_funcs[i]) != NULL ? 1 : 0);
  }
#endif
#if defined(__linux__)
  {
    FILE *kr = fopen("/proc/sys/kernel/osrelease", "r");
    char line[256];
    if (kr) {
      if (fgets(line, sizeof line, kr)) {
        size_t n = strlen(line);
        while (n > 0 && (line[n - 1] == '\n' || line[n - 1] == '\r'))
          line[--n] = 0;
        if (n > 0) printf("kernel_release=%s\n", line);
      }
      fclose(kr);
    }
    kr = fopen("/proc/filesystems", "r");
    if (kr) {
      while (fgets(line, sizeof line, kr)) {
        size_t n = strlen(line);
        char *name = line;
        while (n > 0 && (line[n - 1] == '\n' || line[n - 1] == '\r'))
          line[--n] = 0;
        if (strncmp(name, "nodev", 5) == 0) name += 5;
        while (*name == ' ' || *name == '\t') name++;
        if (*name) printf("fs:%s=1\n", name);
      }
      fclose(kr);
    }
  }
#endif
#if defined(__has_builtin)
#if __has_builtin(__builtin_alloca)
  printf("func:alloca_works=1\n");
#else
  printf("func:alloca_works=0\n");
#endif
#elif defined(__GNUC__) || defined(_MSC_VER)
  printf("func:alloca_works=1\n");
#else
  printf("func:alloca_works=0\n");
#endif
#ifdef GCPKG_HAS_UNISTD
  printf("file:/dev/zero=%d\n", access("/dev/zero", R_OK) == 0 ? 1 : 0);
  printf("file:/dev/null=%d\n", access("/dev/null", R_OK) == 0 ? 1 : 0);
#else
  printf("file:/dev/zero=0\n");
  printf("file:/dev/null=0\n");
#endif
#ifdef FIEMAP_EXTENT_SHARED
  printf("defined:FIEMAP_EXTENT_SHARED_linux_fiemap_h=1\n");
#else
  printf("defined:FIEMAP_EXTENT_SHARED_linux_fiemap_h=0\n");
#endif
#ifdef EXT4_EPOCH_MASK
  printf("defined:EXT4_EPOCH_MASK_ext2fs_ext2_fs_h=1\n");
#else
  printf("defined:EXT4_EPOCH_MASK_ext2fs_ext2_fs_h=0\n");
#endif
#ifdef BLKGETZONESZ
  printf("defined:BLKGETZONESZ_linux_blkzoned_h=1\n");
#else
  printf("defined:BLKGETZONESZ_linux_blkzoned_h=0\n");
#endif
#if defined(PTHREAD_MUTEX_RECURSIVE) || defined(__USE_UNIX98) || defined(__USE_XOPEN2K8) || defined(__USE_GNU)
  printf("defined:PTHREAD_MUTEX_RECURSIVE=1\n");
#else
  printf("defined:PTHREAD_MUTEX_RECURSIVE=0\n");
#endif
#ifdef __STDC_VERSION__
  printf("c_standard=%ld\n", (long)__STDC_VERSION__);
#else
  printf("c_standard=0\n");
#endif
#ifdef __USER_LABEL_PREFIX__
  printf("symbol_prefix=%s\n", GCPKG_STR(__USER_LABEL_PREFIX__));
#else
  printf("symbol_prefix=\n");
#endif
#ifdef __GLIBC__
  printf("defined:__GLIBC___features_h=1\n");
#else
  printf("defined:__GLIBC___features_h=0\n");
#endif
#ifdef CODESET
  printf("defined:CODESET=1\n");
#else
  printf("defined:CODESET=0\n");
#endif
]==]

local probeCatalogCache = {}

local function getenv(k)
    local ok, v = pcall(function() return gcpkg.sys.getenv(k) end)
    return (ok and v) or ""
end

local function first(...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if type(v) == "string" and v ~= "" then return v end
    end
    return ""
end

local function key(s)
    return (tostring(s):lower():gsub("[^a-z0-9]", "_"))
end

local function ackey(s)
    s = tostring(s):lower():gsub("%s*%*", "_p")
    return (s:gsub("[^a-z0-9]", "_"))
end

local function acname(s)
    return (tostring(s):gsub("[^A-Za-z0-9]", "_"))
end

local function normOs(osName)
    local s = tostring(osName or ""):lower()
    if s == "macos" or s == "osx" then return "darwin" end
    return s
end

local function sha256Str(s)
    if gcpkg.sys.sha256_str then
        local h = gcpkg.sys.sha256_str(tostring(s or ""))
        if h and h ~= "" then return h end
    end
    return require("gcpkg.options").short_hash(tostring(s or ""))
end

function M.scalar(v)
    if v == nil then return "" end
    if type(v) == "boolean" then return v and "1" or "" end
    if type(v) == "number" then
        if v == math.floor(v) then return tostring(math.floor(v)) end
        return tostring(v)
    end
    return tostring(v)
end

local function yesno(v)
    v = M.scalar(v)
    if v == "" or v == "0" or v:lower() == "no" or v:lower() == "false" then
        return "no"
    end
    return "yes"
end

local function factTrue(v)
    local s = M.scalar(v)
    return s ~= "" and s ~= "0"
end

function M.load_probes(tripletFamilyDir)
    if probeCatalogCache[tripletFamilyDir] then
        return probeCatalogCache[tripletFamilyDir]
    end
    local p = util.join(tripletFamilyDir, "probes.yaml")
    local raw = fs.isfile(p) and (yaml.parse_file(p) or {}) or {}
    local decls = {}
    for _, d in ipairs(raw.decls or {}) do
        if type(d) == "table" then
            decls[#decls + 1] = {
                d.name or d[1],
                d.headers or d[2] or {},
                d.expr or d[3] or "",
                d.flags or d[4] or {},
            }
        end
    end
    local out = {
        headers = raw.headers or {},
        cxx_header_aliases = raw.cxx_header_aliases or {},
        functions = raw.functions or {},
        members = raw.members or {},
        struct_types = raw.struct_types or {},
        guarded_types = raw.guarded_types or {},
        macros = raw.macros or {},
        types = raw.types or {},
        decls = decls,
    }
    probeCatalogCache[tripletFamilyDir] = out
    return out
end

function M.probe_source(pr)
    local out = { PROLOG }
    for _, f in ipairs(pr.functions or {}) do out[#out + 1] = '"' .. f .. '",' end
    out[#out + 1] = EPILOG
    for _, h in ipairs(pr.headers or {}) do
        out[#out + 1] = string.format(HEADER_TMPL, h, h, h, h)
    end
    for _, t in ipairs(pr.struct_types or {}) do
        out[#out + 1] = string.format(STRUCT_TYPE_TMPL, t, t)
    end
    for _, gt in ipairs(pr.guarded_types or {}) do
        out[#out + 1] = string.format(GUARDED_TYPE_TMPL, gt[2], gt[1], gt[1])
    end
    for _, m in ipairs(pr.macros or {}) do
        out[#out + 1] = string.format(MACRO_TMPL, m, m, m)
    end
    for _, t in ipairs(pr.types or {}) do
        if t:match("^__int") then
            out[#out + 1] = string.format(TYPE_MSVC_TMPL, t, t, t)
        else
            out[#out + 1] = string.format(TYPE_TMPL, t, t)
        end
    end
    out[#out + 1] = [==[
#ifdef GCPKG_HAS_DIR
  printf("type:DIR*=%zu\n", sizeof(DIR *));
  printf("type:DIR *=%zu\n", sizeof(DIR *));
#endif
#if defined(__GLIBC__) && defined(__USE_LARGEFILE64)
  printf("type:off64_t=%zu\n", sizeof(off64_t));
#endif
]==]
    out[#out + 1] = "  return 0;\n}\n"
    return table.concat(out, "\n")
end

local function probeEnv()
    return { CPPFLAGS = "", CFLAGS = "", CXXFLAGS = "", LDFLAGS = "",
             GCPKG_COMPILER_FLAGS = "" }
end

local function probeExec(cmd, opts)
    opts = opts or {}
    local code = gcpkg.sys.exec({
        cmd = cmd, cwd = opts.cwd, env = probeEnv(), quiet = opts.quiet ~= false,
    })
    if code ~= 0 then
        error("probe command failed (exit " .. tostring(code) .. "): " .. table.concat(cmd, " "))
    end
    return code
end

local function probeCapture(cmd, opts)
    opts = opts or {}
    local code, out = gcpkg.sys.capture({ cmd = cmd, cwd = opts.cwd, env = probeEnv() })
    return out or "", code
end

local function probeCompiler(spec)
    local explicit = (type(spec.compiler) == "table" and spec.compiler.cc) or ""
    if explicit ~= "" then return explicit end
    local envCc = getenv("GCPKG_TRIPLET_PROBE_CC")
    if envCc ~= "" then return envCc end
    local tc = require("gcpkg.toolchain")
    local ok, cc = pcall(tc.compiler, "cc")
    if ok and type(cc) == "string" and cc ~= "" then return cc end
    return first(getenv("GCPKG_CC_REAL"), getenv("CC_REAL"), "clang", "cc")
end

local function probeCxxCompiler(spec)
    local explicit = (type(spec.compiler) == "table" and spec.compiler.cxx) or ""
    if explicit ~= "" then return explicit end
    local envCxx = getenv("GCPKG_TRIPLET_PROBE_CXX")
    if envCxx ~= "" then return envCxx end
    local tc = require("gcpkg.toolchain")
    local ok, cxx = pcall(tc.compiler, "cxx")
    if ok and type(cxx) == "string" and cxx ~= "" then return cxx end
    return first(getenv("GCPKG_CXX_REAL"), getenv("CXX_REAL"), "clang++", "c++")
end

local function probeFlags()
    local tc = require("gcpkg.toolchain")
    local out = {}
    local okF, fl = pcall(tc.flags)
    if okF and type(fl) == "table" then
        for _, f in ipairs(fl) do out[#out + 1] = f end
    end
    return out
end

local function probeCxxStandard(cxx, pflags, cxxAbiFlags, probeDir)
    local emptyCpp = util.join(probeDir, "empty.cpp")
    if not fs.isfile(emptyCpp) then fs.write(emptyCpp, "\n") end
    local cmd = { cxx }
    for _, fl in ipairs(pflags or {}) do cmd[#cmd + 1] = fl end
    for _, fl in ipairs(cxxAbiFlags or {}) do cmd[#cmd + 1] = fl end
    cmd[#cmd + 1] = "-dM"
    cmd[#cmd + 1] = "-E"
    cmd[#cmd + 1] = "-x"
    cmd[#cmd + 1] = "c++"
    cmd[#cmd + 1] = emptyCpp
    local out, code = probeCapture(cmd, {})
    if code ~= 0 or type(out) ~= "string" then return 0 end
    return tonumber(out:match("__cplusplus%s+(%d+)")) or 0
end

local function probeLibraryArch(cc, pflags)
    local cmd = { cc }
    for _, fl in ipairs(pflags or {}) do cmd[#cmd + 1] = fl end
    cmd[#cmd + 1] = "-print-search-dirs"
    local out, code = probeCapture(cmd, {})
    if code ~= 0 or type(out) ~= "string" then return nil end
    local pick
    for dir in out:gmatch("[^\r\n:]+") do
        dir = dir:gsub("^%s+", ""):gsub("%s+$", ""):gsub("^=", "")
        local a = dir:match("/([%w_]+%-linux%-gnu[%w_%-%.]*)$") or
                  dir:match("/([%w_]+%-linux%-musl[%w_%-%.]*)$") or
                  dir:match("/([%w_]+%-linux%-android[%w_%-%.]*)$")
        if a then
            if dir == "/usr/lib/" .. a or dir == "/lib/" .. a then
                return a
            end
            pick = pick or a
        end
    end
    return pick
end

local function parseProbe(text)
    local f = { sizes = {}, headers = {}, functions = {}, defined = {},
                members = {}, files = {}, decls = {}, filesystems = {} }
    for line in tostring(text):gmatch("[^\r\n]+") do
        local k, v = line:match("^([^=]+)=(.*)$")
        if k then
            if k == "byte_order" or k == "pointer_size" or k == "arch"
               or k == "os" or k == "compiler_id" or k == "symbol_prefix"
               or k == "c_standard" or k == "kernel_release" then
                if k == "os" then v = normOs(v) end
                f[k] = (k == "pointer_size" or k == "c_standard")
                       and (tonumber(v) or v) or v
            elseif k:sub(1, 5) == "type:" then
                f.sizes[k:sub(6)] = tonumber(v) or ""
            elseif k:sub(1, 7) == "header:" then
                f.headers[k:sub(8)] = tonumber(v) or 0
            elseif k:sub(1, 5) == "func:" then
                local fn = k:sub(6)
                local num = tonumber(v) or 0
                if num == 1 or f.functions[fn] == nil then
                    f.functions[fn] = num
                end
            elseif k:sub(1, 6) == "macro:" then
                local mn = k:sub(7)
                local num = tonumber(v) or 0
                if num == 1 or f.functions[mn] == nil then
                    f.functions[mn] = num
                end
            elseif k:sub(1, 7) == "member:" then
                f.members[k:sub(8)] = tonumber(v) or 0
            elseif k:sub(1, 8) == "defined:" then
                f.defined[k:sub(9)] = tonumber(v) or 0
            elseif k:sub(1, 5) == "file:" then
                f.files[k:sub(6)] = tonumber(v) or 0
            elseif k:sub(1, 3) == "fs:" then
                f.filesystems[k:sub(4)] = tonumber(v) or 1
            end
        end
    end
    return f
end

local function probeStaticCross(cc, pflags, probeDir, pr)
    local f = { sizes = {}, headers = {}, functions = {}, defined = {},
                members = {}, files = {}, decls = {}, filesystems = {} }
    local emptyC = util.join(probeDir, "empty.c")
    if not fs.isfile(emptyC) then fs.write(emptyC, "\n") end
    local cmd = { cc }
    for _, fl in ipairs(pflags or {}) do cmd[#cmd + 1] = fl end
    cmd[#cmd + 1] = "-dM"
    cmd[#cmd + 1] = "-E"
    cmd[#cmd + 1] = "-x"
    cmd[#cmd + 1] = "c"
    cmd[#cmd + 1] = emptyC
    local dm, code = probeCapture(cmd, {})
    if code ~= 0 or dm == "" then return nil end
    local defs = {}
    for line in dm:gmatch("[^\r\n]+") do
        local k, v = line:match("^#define%s+([%w_]+)%s*(.*)$")
        if k then defs[k] = v end
    end
    local bo = defs["__BYTE_ORDER__"]
    local big = defs["__ORDER_BIG_ENDIAN__"]
    f.byte_order = (bo and big and bo == big) and "big" or "little"
    f.pointer_size = tonumber(defs["__SIZEOF_POINTER__"]) or 8
    if defs["__x86_64__"] or defs["_M_X64"] then f.arch = "x86_64"
    elseif defs["__aarch64__"] or defs["_M_ARM64"] then f.arch = "aarch64"
    elseif defs["__i386__"] or defs["_M_IX86"] then f.arch = "x86"
    elseif defs["__arm__"] or defs["_M_ARM"] then f.arch = "arm"
    elseif defs["__riscv"] then f.arch = (defs["__riscv_xlen"] == "64") and "riscv64" or "riscv32"
    elseif defs["__powerpc64__"] then f.arch = "ppc64"
    else f.arch = "unknown" end

    if defs["__linux__"] then f.os = "linux"
    elseif defs["__APPLE__"] then f.os = "darwin"
    elseif defs["_WIN32"] then f.os = "windows"
    elseif defs["__FreeBSD__"] then f.os = "freebsd"
    else f.os = "unknown" end

    if defs["__clang__"] then f.compiler_id = "clang"
    elseif defs["__GNUC__"] then f.compiler_id = "gcc"
    elseif defs["_MSC_VER"] then f.compiler_id = "msvc"
    else f.compiler_id = "unknown" end

    f.c_standard = tonumber((defs["__STDC_VERSION__"] or "0"):gsub("[LlUu]+$", "")) or 0
    f.symbol_prefix = defs["__USER_LABEL_PREFIX__"] or ""

    local sizeMap = {
        ["char"] = 1,
        ["short"] = tonumber(defs["__SIZEOF_SHORT__"]),
        ["int"] = tonumber(defs["__SIZEOF_INT__"]),
        ["unsigned"] = tonumber(defs["__SIZEOF_INT__"]),
        ["unsigned int"] = tonumber(defs["__SIZEOF_INT__"]),
        ["long"] = tonumber(defs["__SIZEOF_LONG__"]),
        ["unsigned long"] = tonumber(defs["__SIZEOF_LONG__"]),
        ["long long"] = tonumber(defs["__SIZEOF_LONG_LONG__"]),
        ["unsigned long long"] = tonumber(defs["__SIZEOF_LONG_LONG__"]),
        ["void *"] = f.pointer_size, ["void*"] = f.pointer_size,
        ["size_t"] = tonumber(defs["__SIZEOF_SIZE_T__"]) or f.pointer_size,
        ["ssize_t"] = tonumber(defs["__SIZEOF_SIZE_T__"]) or f.pointer_size,
        ["ptrdiff_t"] = tonumber(defs["__SIZEOF_PTRDIFF_T__"]) or f.pointer_size,
        ["intptr_t"] = f.pointer_size, ["uintptr_t"] = f.pointer_size,
        ["float"] = tonumber(defs["__SIZEOF_FLOAT__"]),
        ["double"] = tonumber(defs["__SIZEOF_DOUBLE__"]),
        ["long double"] = tonumber(defs["__SIZEOF_LONG_DOUBLE__"]),
        ["wchar_t"] = tonumber(defs["__SIZEOF_WCHAR_T__"]),
        ["int8_t"] = 1, ["uint8_t"] = 1,
        ["int16_t"] = 2, ["uint16_t"] = 2,
        ["int32_t"] = 4, ["uint32_t"] = 4,
        ["int64_t"] = 8, ["uint64_t"] = 8,
        ["intmax_t"] = 8, ["uintmax_t"] = 8,
    }
    for t, sz in pairs(sizeMap) do if sz then f.sizes[t] = sz end end

    local ppLines = {
        "#define _GNU_SOURCE",
        "#if defined(__has_include) && __has_include(<math.h>)", "#include <math.h>", "#endif",
        "#if defined(__has_include) && __has_include(<limits.h>)", "#include <limits.h>", "#endif",
        "#if defined(__has_include) && __has_include(<stdint.h>)", "#include <stdint.h>", "#endif",
    }
    for idx, h in ipairs(pr.headers or {}) do
        ppLines[#ppLines + 1] = string.format("#if defined(__has_include) && __has_include(<%s>)\nGCPKG_HDR_%d=1\n#else\nGCPKG_HDR_%d=0\n#endif", h, idx, idx)
    end
    for idx, m in ipairs(pr.macros or {}) do
        ppLines[#ppLines + 1] = string.format("#ifdef %s\nGCPKG_MAC_%d=1\n#else\nGCPKG_MAC_%d=0\n#endif", m, idx, idx)
    end
    local ppSrc = util.join(probeDir, "cross_headers.c")
    fs.write(ppSrc, table.concat(ppLines, "\n") .. "\n")
    local pcmd = { cc }
    for _, fl in ipairs(pflags or {}) do pcmd[#pcmd + 1] = fl end
    pcmd[#pcmd + 1] = "-E"
    pcmd[#pcmd + 1] = "-P"
    pcmd[#pcmd + 1] = ppSrc
    local ppOut, ppCode = probeCapture(pcmd, {})
    if ppCode == 0 and ppOut ~= "" then
        for idx, val in ppOut:gmatch("GCPKG_HDR_(%d+)=(%d)") do
            local h = (pr.headers or {})[tonumber(idx)]
            if h then f.headers[h] = tonumber(val) or 0 end
        end
        for idx, val in ppOut:gmatch("GCPKG_MAC_(%d+)=(%d)") do
            local m = (pr.macros or {})[tonumber(idx)]
            if m then f.functions[m] = tonumber(val) or 0 end
        end
    end
    f.cross_static_probe = true
    return f
end

function M.apply_overrides(f, ov)
    if type(ov) ~= "table" then return f end
    local nested = {
        headers = "headers", functions = "functions", sizes = "sizes",
        defined = "defined", members = "members", files = "files",
        decls = "decls", declarations = "decls", filesystems = "filesystems",
    }
    for k, v in pairs(ov) do
        local dest = nested[k]
        if dest then
            if type(v) == "table" then
                f[dest] = f[dest] or {}
                for n, x in pairs(v) do f[dest][n] = x end
            end
        elseif k == "os" then
            f.os = normOs(v)
        else
            f[k] = v
        end
    end
    return f
end

function M.write_facts(factsDir, name, f)
    fs.mkdirs(factsDir)
    local l = {
        "schema: 1",
        "triplet: " .. name,
        "compiler: " .. tostring(f.compiler or ""),
        "compiler_id: " .. tostring(f.compiler_id or ""),
        "os: " .. tostring(f.os or ""),
        "arch: " .. tostring(f.arch or ""),
        "byte_order: " .. tostring(f.byte_order or ""),
        "pointer_size: " .. M.scalar(f.pointer_size),
        "c_standard: " .. M.scalar(f.c_standard),
        "cxx_standard: " .. M.scalar(f.cxx_standard),
        "library_arch: " .. tostring(f.library_arch or ""),
        "kernel_release: " .. tostring(f.kernel_release or ""),
        "headers:",
    }
    local function dumpMap(tbl)
        local names = {}
        for n in pairs(tbl or {}) do names[#names + 1] = n end
        table.sort(names)
        for _, n in ipairs(names) do
            l[#l + 1] = "  " .. n .. ": " .. M.scalar(tbl[n])
        end
    end
    dumpMap(f.headers)
    l[#l + 1] = "functions:"
    dumpMap(f.functions)
    if next(f.filesystems or {}) then l[#l + 1] = "filesystems:"; dumpMap(f.filesystems) end
    if next(f.decls or {}) then l[#l + 1] = "declarations:"; dumpMap(f.decls) end
    l[#l + 1] = "files:"; dumpMap(f.files)
    l[#l + 1] = "defined:"; dumpMap(f.defined)
    l[#l + 1] = "members:"; dumpMap(f.members)
    l[#l + 1] = "sizes:"; dumpMap(f.sizes)
    fs.write(util.join(factsDir, name .. ".facts.yaml"), table.concat(l, "\n") .. "\n")
end

-- Build a toolchain preset table from a triplet spec.
function M.build_preset(name, spec)
    local p = { name = name }
    local comp = type(spec.compiler) == "table" and spec.compiler or {}
    local tgt = type(spec.target) == "table" and spec.target or {}
    local abi = type(spec.abi) == "table" and spec.abi or {}

    if comp.cc and comp.cc ~= "" then p.cc = comp.cc end
    if comp.cxx and comp.cxx ~= "" then p.cxx = comp.cxx end
    if comp.ld and comp.ld ~= "" then p.ld = comp.ld end
    if comp.llvm_home and comp.llvm_home ~= "" then p.llvm_home = comp.llvm_home end

    if not p.cc and tgt.compiler then
        local fam = tostring(tgt.compiler):lower()
        if fam == "gcc" then
            p.cc = "gcc"
            p.cxx = p.cxx or "g++"
            p.abi_backend = p.abi_backend or "gcc"
            p.ld = p.ld or "ld"
        end
    end

    local function normArch(a)
        a = tostring(a or ""):lower()
        if a == "arm64" then return "aarch64" end
        if a == "amd64" then return "x86_64" end
        return a
    end
    local hostOs = normOs(gcpkg.sys.os())
    local hostArch = normArch(gcpkg.sys.arch())
    local tgtOs = tgt.os and normOs(tgt.os) or hostOs
    local tgtArch = tgt.arch and normArch(tgt.arch) or hostArch
    if tgt.triple and tgt.triple ~= "" then
        local okTc, tcMod = pcall(require, "gcpkg.toolchain")
        local hostTriple = (okTc and tcMod and tcMod.host_triple) and tcMod.host_triple() or ""
        local hostLibc = nil
        if hostOs == "linux" then
            local okHf, hfMod = pcall(require, "gcpkg.host_facts")
            if okHf and hfMod and hfMod.collect then
                local okC, hf = pcall(hfMod.collect, { skip_gpu = true })
                if okC and type(hf) == "table" then hostLibc = hf.libc end
            end
        end
        local libcDiffers = (hostOs == "linux" and tgtOs == "linux") and (
            (hostLibc == "musl" and tgt.triple:find("gnu", 1, true) ~= nil) or
            (hostLibc ~= "musl" and tgt.triple:find("musl", 1, true) ~= nil)
        )
        if tgtOs ~= hostOs or tgtArch ~= hostArch or libcDiffers or (hostTriple ~= "" and tgt.triple ~= hostTriple) then
            p.target = tgt.triple
        end
    elseif tgtOs ~= hostOs or tgtArch ~= hostArch then
        if tgtOs == "linux" then
            p.target = tgtArch .. "-linux-gnu"
        elseif tgtOs == "darwin" then
            p.target = tgtArch .. "-apple-darwin"
        elseif tgtOs == "windows" then
            p.target = tgtArch .. "-pc-windows-msvc"
        end
    end
    if tgt.sysroot and tgt.sysroot ~= "" then p.sysroot = tgt.sysroot end
    if tgt.cross_prefix and tgt.cross_prefix ~= "" then p.cross_prefix = tgt.cross_prefix end

    for _, k in ipairs({ "libc", "libc_version", "cxx_stdlib", "cxx11_abi",
                         "isa", "gpu_arch", "numa", "abi_backend" }) do
        if abi[k] ~= nil and tostring(abi[k]) ~= "" then p[k] = abi[k] end
    end
    if abi.backend and not p.abi_backend then p.abi_backend = abi.backend end
    if abi.stdlib and not p.cxx_stdlib then p.cxx_stdlib = abi.stdlib end
    return p
end

-- Standard probe implementation used by triplet plugins unless overridden.
function M.probe_triplet(name, spec, pr, opts)
    opts = opts or {}
    local tc = require("gcpkg.toolchain")
    local abiMod = require("gcpkg.abi")
    local hfMod = require("gcpkg.host_facts")

    -- When probing a triplet different from the active toolchain preset (e.g.
    -- `gcpkg triplet show arm64-linux-clang` on an x64 host), derive compiler,
    -- flags, and isCross from `spec` instead of the active host toolchain.
    local activePresetName = tc.state and tc.state.triplet_preset and tc.state.triplet_preset.name
    local useSpecPreset = (name ~= "native") and (name ~= activePresetName)
    local cc, cxx, pflags, isCross, cxxAbiFlags
    if useSpecPreset then
        local preset = M.build_preset(name, spec or {})
        cc = preset.cc or probeCompiler(spec or {})
        cxx = preset.cxx or probeCxxCompiler(spec or {})
        pflags = {}
        local ccFam = tc.family and tc.family(cc) or "clang"
        if preset.target and ccFam ~= "gcc" then
            pflags[#pflags + 1] = "--target=" .. preset.target
        end
        if preset.sysroot then
            pflags[#pflags + 1] = "--sysroot=" .. preset.sysroot
        end
        isCross = (preset.target ~= nil and preset.target ~= "" and preset.target ~= tc.host_triple())
        cxxAbiFlags = {}
        if preset.cxx_stdlib == "libc++" and ccFam == "clang" then
            cxxAbiFlags[#cxxAbiFlags + 1] = "-stdlib=libc++"
        end
    else
        cc = probeCompiler(spec or {})
        cxx = probeCxxCompiler(spec or {})
        pflags = probeFlags()
        isCross = tc.is_cross()
        local okA, afl = pcall(tc.cxx_abi_flags)
        cxxAbiFlags = (okA and type(afl) == "table") and afl or {}
    end
    local tcFp = useSpecPreset and ("preset:" .. name) or tc.fingerprint("cxx")

    local probeDir = util.join(util.join(require("gcpkg.paths").state_root(), "probe"), key(name))
    fs.mkdirs(probeDir)
    local probeSrc = M.probe_source(pr)
    local abiProf = tc.abi_profile()
    local hf = hfMod.collect({ skip_gpu = true })
    local okLd, ldVal = pcall(tc.linker)
    local sigPayload = table.concat({
        tostring(cc), tostring(cxx), tostring((okLd and ldVal) or ""),
        table.concat(pflags, " "),
        table.concat(cxxAbiFlags, " "),
        tostring(tcFp or ""), tostring(abiMod.short_tag(abiProf) or ""),
        tostring(hf.kernel_version or ""),
        tostring(hf.libc or ""), tostring(hf.libc_version or ""),
        tostring(isCross),
        tostring(probeSrc),
        json.encode(pr.decls or {}),
        json.encode(pr.members or {}),
        json.encode(pr.cxx_header_aliases or {}),
    }, "|")
    local probeSig = sha256Str(sigPayload)

    local cacheFile = util.join(probeDir, "facts.cache.json")
    local f
    if not opts.force_probe and fs.isfile(cacheFile) then
        local ok, saved = pcall(function() return json.decode(fs.read(cacheFile) or "") end)
        if ok and type(saved) == "table" and saved._sig == probeSig and type(saved.facts) == "table" then
            f = saved.facts
        end
    end
    if not f then
        if isCross then
            f = probeStaticCross(cc, pflags, probeDir, pr)
        end
        if not f then
            local src = util.join(probeDir, "platform.c")
            local exeExt = (normOs(gcpkg.sys.os()) == "windows") and ".exe" or ""
            local exe = util.join(probeDir, "platform" .. exeExt)
            fs.write(src, probeSrc)
            local function buildNativeCmd(extra)
                local c = { cc }
                for _, fl in ipairs(pflags) do c[#c + 1] = fl end
                c[#c + 1] = "-O0"
                c[#c + 1] = "-o"
                c[#c + 1] = exe
                c[#c + 1] = src
                for _, fl in ipairs(extra) do c[#c + 1] = fl end
                return c
            end
            local ok = pcall(probeExec, buildNativeCmd({ "-Wl,--no-as-needed", "-ldl", "-lm", "-lpthread" }), { quiet = true })
            if not ok then ok = pcall(probeExec, buildNativeCmd({ "-ldl", "-lm", "-lpthread" }), { quiet = true }) end
            if not ok then ok = pcall(probeExec, buildNativeCmd({ "-lm", "-lpthread" }), { quiet = true }) end
            if not ok then ok = pcall(probeExec, buildNativeCmd({}), { quiet = true }) end
            if ok then
                local out, rc = probeCapture({ exe }, {})
                if rc == 0 and type(out) == "string" and out ~= "" then
                    f = parseProbe(out)
                end
            end
            if not f then
                local okLog, logMod = pcall(require, "gcpkg.log")
                if okLog and logMod and logMod.warn then
                    logMod.warn("triplet '" .. name .. "': native probe binary failed; falling back to static preprocessor probe")
                end
                f = probeStaticCross(cc, pflags, probeDir, pr)
            end
            if not f then
                error("gcpkg triplet '" .. name .. "' probe produced no output (compiler " .. tostring(cc) .. ")")
            end
        end

        -- Probe optional struct members & declarations via parallel -fsyntax-only tasks
        -- (avoids monolithic platform.c compile failures on macOS/Windows missing optional fields).
        local decls = pr.decls or {}
        local members = pr.members or {}
        local tasks, taskMeta = {}, {}
        for _, m in ipairs(members) do
            local mkey = tostring(m[1]) .. " " .. tostring(m[3])
            local msrc = util.join(probeDir, "member-" .. key(mkey) .. ".c")
            fs.write(msrc, table.concat({
                "#define _GNU_SOURCE",
                "#include <" .. tostring(m[4]) .. ">",
                "int main(void) { return (int)(sizeof(((" .. tostring(m[2]) .. " *)0)->" .. tostring(m[3]) .. ") > 0); }",
            }, "\n") .. "\n")
            local mcmd = { cc }
            for _, fl in ipairs(pflags) do mcmd[#mcmd + 1] = fl end
            mcmd[#mcmd + 1] = "-fsyntax-only"
            mcmd[#mcmd + 1] = msrc
            tasks[#tasks + 1] = { cmd = mcmd, env = probeEnv(), quiet = true }
            taskMeta[#taskMeta + 1] = { kind = "member", key = mkey }
        end
        for _, d in ipairs(decls) do
            local lines = {}
            for _, h in ipairs(d[2] or {}) do lines[#lines + 1] = "#include <" .. h .. ">" end
            lines[#lines + 1] = "int main(void) { (void)(" .. tostring(d[3] or "") .. "); return 0; }"
            local dsrc = util.join(probeDir, "decl-" .. d[1] .. ".c")
            fs.write(dsrc, table.concat(lines, "\n") .. "\n")
            local dcmd = { cc }
            for _, fl in ipairs(pflags) do dcmd[#dcmd + 1] = fl end
            for _, fl in ipairs(d[4] or {}) do dcmd[#dcmd + 1] = fl end
            dcmd[#dcmd + 1] = "-Werror=implicit-function-declaration"
            dcmd[#dcmd + 1] = "-fsyntax-only"
            dcmd[#dcmd + 1] = dsrc
            tasks[#tasks + 1] = { cmd = dcmd, env = probeEnv(), quiet = true }
            taskMeta[#taskMeta + 1] = { kind = "decl", name = d[1] }
        end
        if #tasks > 0 then
            f.decls = f.decls or {}
            f.members = f.members or {}
            local results
            if gcpkg.sys.parallel_exec and #tasks > 1 then
                results = gcpkg.sys.parallel_exec(tasks, { jobs = math.min(#tasks, 8) })
            else
                results = {}
                for i, t in ipairs(tasks) do results[i] = { code = gcpkg.sys.exec(t) } end
            end
            for i, meta in ipairs(taskMeta) do
                local okTask = results[i] and results[i].code == 0
                if meta.kind == "member" then
                    f.members[meta.key] = okTask and 1 or 0
                else
                    f.decls[meta.name] = okTask and 1 or 0
                    if not okTask then f.functions[meta.name] = 0
                    elseif f.functions[meta.name] == nil then f.functions[meta.name] = 1 end
                end
            end
        end

        local function present(v)
            v = M.scalar(v)
            return v ~= "" and v ~= "0"
        end
        for cxxH, cH in pairs(pr.cxx_header_aliases or {}) do
            if present(f.headers[cH]) then f.headers[cxxH] = 1
            elseif present(f.headers[cxxH]) then f.headers[cH] = 1 end
        end
        f.library_arch = probeLibraryArch(cc, pflags)
        f.cxx_standard = probeCxxStandard(cxx, pflags, cxxAbiFlags, probeDir)
        f.cxx17_capable = f.cxx_standard >= 201703
        f.cxx20_capable = f.cxx_standard >= 202002
        if tostring(f.kernel_release or "") ~= "" then
            local maj, min = tostring(f.kernel_release):match("^(%d+)%.(%d+)")
            f.kernel_major = tonumber(maj) or 0
            f.kernel_minor = tonumber(min) or 0
        end
        f.c_standard = tonumber(f.c_standard) or 0
        f.c11_capable = f.c_standard >= 201112
        f.c17_capable = f.c_standard >= 201710
        pcall(function() fs.write(cacheFile, json.encode({ _sig = probeSig, facts = f })) end)
    end
    f.compiler = cc
    f.triplet = name
    return f
end

function M.cmake_fact_lines(f)
    local lines = {}
    local function emit(kind, name, value)
        local k = key(kind .. "_" .. tostring(name)):upper()
        local v = M.scalar(value)
        if v == "0" or v:lower() == "false" or v:lower() == "no" then v = "" end
        lines[#lines + 1] = 'set(GCPKG_FACT_' .. k .. ' "' .. v .. '")'
    end
    for n, v in pairs(f.headers or {}) do emit("header", n, v) end
    for n, v in pairs(f.functions or {}) do
        emit("func", n, v)
        emit("symbol", n, v)
    end
    for n, v in pairs(f.sizes or {}) do
        emit("type", n, v)
        if n == "lconv" then emit("type", "struct lconv", v) end
    end
    for n, v in pairs(f.members or {}) do
        emit("member", n, v)
        if not n:match("^struct%s") then emit("member", "struct " .. n, v) end
    end
    table.sort(lines)
    return lines
end

function M.cmake_defines(name, f)
    local big = (tostring(f.byte_order) == "big")
    local pointer_size = tonumber(f.pointer_size)
    return {
        CMAKE_C_BYTE_ORDER = big and "BIG_ENDIAN" or "LITTLE_ENDIAN",
        CMAKE_CXX_BYTE_ORDER = big and "BIG_ENDIAN" or "LITTLE_ENDIAN",
        big_endian = big and "1" or "0",
        GCPKG_TRIPLET = name,
        CMAKE_LIBRARY_ARCHITECTURE = f.library_arch,
        CMAKE_C_LIBRARY_ARCHITECTURE = f.library_arch,
        CMAKE_CXX_LIBRARY_ARCHITECTURE = f.library_arch,
        CMAKE_SIZEOF_VOID_P = pointer_size,
        CMAKE_C_SIZEOF_DATA_PTR = pointer_size,
        CMAKE_CXX_SIZEOF_DATA_PTR = pointer_size,
    }
end

function M.autotools_args(f, pr, opts)
    opts = opts or {}
    local a = {
        "ac_cv_c_bigendian=" .. ((tostring(f.byte_order) == "big") and "yes" or "no"),
    }
    for n, v in pairs(f.headers or {}) do
        a[#a + 1] = "ac_cv_header_" .. ackey(n) .. "=" .. yesno(v)
    end
    for n, v in pairs(f.functions or {}) do
        a[#a + 1] = "ac_cv_func_" .. ackey(n) .. "=" .. yesno(v)
    end
    local structMembers = {}
    for _, m in ipairs((pr and pr.members) or {}) do
        if tostring(m[2]):match("^struct%s") then
            structMembers[m[1] .. " " .. m[3]] = true
        end
    end
    for n, v in pairs(f.members or {}) do
        a[#a + 1] = "ac_cv_member_" .. (structMembers[n] and "struct_" or "") ..
                    ackey(n) .. "=" .. yesno(v)
    end
    for n, v in pairs(f.files or {}) do
        a[#a + 1] = "ac_cv_file_" .. ackey(n) .. "=" .. yesno(v)
    end
    local LIBM = { cos = 1, sin = 1, tan = 1, sqrt = 1, pow = 1, log = 1,
                   log10 = 1, exp = 1, fmod = 1, ldexp = 1, floor = 1,
                   ceil = 1, round = 1, trunc = 1, hypot = 1, atan = 1,
                   atan2 = 1, acos = 1, asin = 1, fabs = 1, lround = 1 }
    local hasMathH = factTrue((f.headers or {})["math.h"])
    for n, v in pairs(f.functions or {}) do
        if n ~= "dlsym" then
            local answer = "no"
            if factTrue(v) then answer = LIBM[n] and "-lm" or "none required"
            elseif LIBM[n] and hasMathH then answer = "-lm" end
            a[#a + 1] = "ac_cv_search_" .. ackey(n) .. "=" .. answer
        end
    end
    for _, pair in ipairs(opts.lib_facts or {}) do
        local lib, fn = tostring(pair[1]), tostring(pair[2])
        local raw = (f.functions or {})[fn]
        if raw == nil or not factTrue(raw) then
            a[#a + 1] = "ac_cv_lib_" .. ackey(lib) .. "_" .. ackey(fn) .. "=no"
        end
    end
    for n, v in pairs(f.defined or {}) do
        local yn = yesno(v)
        a[#a + 1] = "ac_cv_defined_" .. acname(n) .. "=" .. yn
        a[#a + 1] = "ac_cv_have_decl_" .. acname(n) .. "=" .. yn
    end
    for n, v in pairs(f.sizes or {}) do
        if tonumber(v) then
            local k = ackey(n)
            a[#a + 1] = "ac_cv_sizeof_" .. k .. "=" .. M.scalar(v)
            a[#a + 1] = "ac_cv_c_" .. k .. "=yes"
            a[#a + 1] = "ac_cv_type_" .. k .. "=yes"
        end
    end
    local tc = require("gcpkg.toolchain")
    local ccWrap = first(opts.cc, getenv("CC"), getenv("GCPKG_CC_REAL"), tostring(f.compiler or tc.compiler_for_files("cc")))
    local cxxWrap = first(opts.cxx, getenv("CXX"), getenv("GCPKG_CXX_REAL"), tc.compiler_for_files("cxx"))
    local cppWrap = first(opts.cpp, getenv("CPP"), ccWrap .. " -E")
    local gnu = (f.compiler_id == "clang" or f.compiler_id == "gcc") and "yes" or "no"
    local objext = (f.compiler_id == "msvc") and "obj" or "o"
    local exeext = (f.os == "windows") and ".exe" or ""
    local function canonical_gnu_triple(t)
        if t and t:match("^[^%-]+%-linux%-") then
            local archPart = t:match("^([^%-]+)%-linux%-")
            local vendor = (archPart == "x86_64" or (archPart and archPart:match("^i[3-6]86$"))) and "pc" or "unknown"
            return t:gsub("^([^%-]+)%-linux%-", "%1-" .. vendor .. "-linux-", 1)
        end
        return t
    end
    local build = canonical_gnu_triple(tc.host_triple())
    local host = canonical_gnu_triple(tc.target_triplet())
    a[#a + 1] = "ac_cv_build=" .. build
    a[#a + 1] = "ac_cv_host=" .. host
    a[#a + 1] = "ac_cv_target=" .. host
    a[#a + 1] = "ac_cv_prog_CC=" .. ccWrap
    a[#a + 1] = "ac_cv_prog_ac_ct_CC=" .. ccWrap
    a[#a + 1] = "ac_cv_prog_CPP=" .. cppWrap
    a[#a + 1] = "ac_cv_prog_CXX=" .. cxxWrap
    a[#a + 1] = "ac_cv_prog_ac_ct_CXX=" .. cxxWrap
    a[#a + 1] = "ac_cv_prog_CXXCPP=" .. cxxWrap .. " -E"
    a[#a + 1] = "ac_cv_objext=" .. objext
    a[#a + 1] = "ac_cv_exeext=" .. exeext
    a[#a + 1] = "ac_cv_c_compiler_gnu=" .. gnu
    a[#a + 1] = "ac_cv_prog_cc_g=yes"
    a[#a + 1] = "ac_cv_prog_cc_c89="
    a[#a + 1] = "ac_cv_prog_gcc_traditional=no"
    a[#a + 1] = "ac_cv_c_const=yes"
    a[#a + 1] = "ac_cv_c_inline=inline"
    if factTrue((f.headers or {})["stdlib.h"]) then a[#a + 1] = "ac_cv_header_stdc=yes" end
    if factTrue((f.headers or {})["time.h"]) then a[#a + 1] = "ac_cv_header_time=yes" end
    if factTrue((f.functions or {})["dlsym"]) then
        a[#a + 1] = "ac_cv_search_dlsym=" .. ((f.os == "linux") and "-ldl" or "none required")
    end
    for _, x in ipairs({ { "pthread", "pthread_join" }, { "rt", "clock_gettime" },
                         { "dl", "dlopen" }, { "m", "cos" } }) do
        if factTrue((f.functions or {})[x[2]]) then
            a[#a + 1] = "ac_cv_lib_" .. x[1] .. "_" .. x[2] .. "=yes"
        end
    end
    local installCmd = first(getenv("GCPKG_INSTALL"), getenv("INSTALL"), "/usr/bin/install -c")
    if installCmd:sub(1, 1) ~= "/" and not installCmd:match("^%a:") then
        installCmd = "/usr/bin/install -c"
    end
    local resolvedLd = (pcall(tc.linker) and tc.linker()) or "ld"
    local function bt(n) return tc.bintool and tc.bintool(n) or n end
    local tools = {
        { "ac_cv_path_install", nil, installCmd },
        { "ac_cv_path_mkdir", "MKDIR", "mkdir" },
        { "ac_cv_path_GREP", "GREP", "grep" },
        { "ac_cv_path_EGREP", "EGREP", "grep -E" },
        { "ac_cv_path_SED", "SED", "sed" },
        { "ac_cv_prog_AWK", "AWK", "awk" },
        { "ac_cv_prog_LN_S", "LN_S", "ln -s" },
        { "ac_cv_prog_AR", "AR", bt("ar") },
        { "ac_cv_prog_RANLIB", "RANLIB", bt("ranlib") },
        { "ac_cv_prog_STRIP", "STRIP", bt("strip") },
        { "ac_cv_prog_NM", "NM", bt("nm") },
        { "ac_cv_prog_LD", "LD", resolvedLd },
        { "ac_cv_prog_OBJDUMP", "OBJDUMP", bt("objdump") },
        { "ac_cv_prog_AS", "AS", bt("as") },
    }
    if f.os ~= "windows" then
        tools[#tools + 1] = { "ac_cv_prog_DLLTOOL", "DLLTOOL", "no" }
        tools[#tools + 1] = { "ac_cv_prog_WINDRES", "WINDRES", "no" }
    end
    for _, t in ipairs(tools) do
        a[#a + 1] = t[1] .. "=" .. (t[2] and first(getenv(t[2]), t[3]) or t[3])
    end
    a[#a + 1] = "ac_cv_prog_make_make_set=yes"
    if f.os ~= "darwin" and f.os ~= "macos" then
        a[#a + 1] = "ac_cv_prog_DSYMUTIL=no"
        a[#a + 1] = "ac_cv_prog_LIPO=no"
        a[#a + 1] = "ac_cv_prog_OTOOL=no"
        a[#a + 1] = "ac_cv_prog_OTOOL64=no"
        a[#a + 1] = "ac_cv_prog_NMEDIT=no"
    end
    if f.os == "linux" then
        a[#a + 1] = "ac_cv_lib_dld_shl_load=no"
        a[#a + 1] = "ac_cv_lib_svld_dlopen=no"
        a[#a + 1] = "ac_cv_lib_dld_dld_link=no"
        a[#a + 1] = "ac_cv_func_shl_load=no"
        a[#a + 1] = "ac_cv_func_dld_link=no"
        if factTrue((f.functions or {})["fork"]) then a[#a + 1] = "ac_cv_func_fork_works=yes" end
        if factTrue((f.functions or {})["vfork"]) then a[#a + 1] = "ac_cv_func_vfork_works=yes" end
        if factTrue((f.functions or {})["getpgrp"]) then a[#a + 1] = "ac_cv_func_getpgrp_void=yes" end
        if factTrue((f.functions or {})["setpgrp"]) then a[#a + 1] = "ac_cv_func_setpgrp_void=yes" end
    end
    table.sort(a)
    return util.uniq(a)
end

-- Helper called by `core-ports/triplets/<name>/triplet.lua` to define a triplet plugin
-- with optional custom hooks (`preset`, `probe`, `cmake_defines`, `cmake_fact_lines`,
-- `autotools_args`, `facts`, `target`, `abi`, `compiler`).
function M.define(portDir, overrides)
    overrides = overrides or {}
    local familyDir = util.dirname(portDir)
    local name = overrides.name or util.basename(portDir)
    local metaPath = util.join(portDir, "features.yaml")
    local meta = fs.isfile(metaPath) and (yaml.parse_file(metaPath) or {}) or {}
    local pr = M.load_probes(familyDir)

    local plugin = {
        name = name,
        description = overrides.description or meta.description or ("Triplet " .. name),
        target = util.merge(util.deepcopy(meta.target or {}), overrides.target or {}),
        abi = util.merge(util.deepcopy(meta.abi or {}), overrides.abi or {}),
        compiler = util.merge(util.deepcopy(meta.compiler or {}), overrides.compiler or {}),
        facts = util.merge(util.deepcopy(meta.facts or {}), overrides.facts or {}),
        probes = pr,
    }
    if plugin.target.os then plugin.target.os = normOs(plugin.target.os) end

    plugin.preset = overrides.preset or function(spec)
        local eff = (type(spec) == "table" and spec.name) or name
        return M.build_preset(eff, spec or plugin)
    end
    plugin.probe = overrides.probe or function(spec, opts)
        local eff = (type(spec) == "table" and spec.name) or name
        return M.probe_triplet(eff, spec or plugin, pr, opts)
    end
    plugin.cmake_fact_lines = overrides.cmake_fact_lines or function(f)
        return M.cmake_fact_lines(f)
    end
    plugin.cmake_defines = overrides.cmake_defines or function(f)
        local eff = (type(f) == "table" and f.triplet) or name
        return M.cmake_defines(eff, f)
    end
    plugin.autotools_args = overrides.autotools_args or function(f, opts)
        return M.autotools_args(f, pr, opts)
    end
    plugin.probe_source = overrides.probe_source or function()
        return M.probe_source(pr)
    end
    plugin.apply_overrides = M.apply_overrides
    plugin.write_facts = M.write_facts
    plugin.scalar = M.scalar
    plugin.sanitize_host_path = M.sanitize_host_path
    return plugin
end

-- Host-OS PATH sanitization (e.g. stripping WSL `/mnt/<drive>/` Windows host
-- entries that cause 9p stalls and `.exe` collisions while preserving the
-- active gcpkg store root when it resides on a mounted drive).
function M.sanitize_host_path(rawPath, keepRoot)
    if gcpkg.sys.os() ~= "linux" then return rawPath end
    rawPath = tostring(rawPath or "")
    if not rawPath:find("/mnt/", 1, true) then return rawPath end
    local keep = keepRoot and tostring(keepRoot):gsub("/+$", "") or nil
    local keepPfx = keep and (keep .. "/") or nil
    local kept, dropped = {}, 0
    for seg in rawPath:gmatch("[^:]+") do
        local inKeep = keep and ((seg == keep) or (seg:sub(1, #keepPfx) == keepPfx))
        if not inKeep and (seg:match("^/mnt/[a-zA-Z]/") or seg:match("^/mnt/[a-zA-Z]$")) then
            dropped = dropped + 1
        else
            kept[#kept + 1] = seg
        end
    end
    if dropped > 0 and #kept > 0 then
        return table.concat(kept, ":")
    end
    return rawPath
end

-- Build procedure helper for `core-ports/triplets/<name>/build.lua` (mirrors `channels/_common.lua`).
function M.triplet_port()
    return {
        build = function(ctx)
            local name = util.basename(ctx.port_dir)
            local shareRoot = util.join(ctx.prefix, "share", "gcpkg-triplets")
            local dst = util.join(shareRoot, name)
            fs.mkdirs(dst)
            local tripletLua = util.join(ctx.port_dir, "triplet.lua")
            assert(fs.isfile(tripletLua), "gcpkg: triplets/" .. name .. ": missing triplet.lua at " .. tripletLua)
            for _, fn in ipairs({ "triplet.lua", "features.yaml" }) do
                local src = util.join(ctx.port_dir, fn)
                if fs.isfile(src) then
                    fs.copy(src, util.join(dst, fn))
                end
            end
            local parentDir = util.dirname(ctx.port_dir)
            for _, sharedFn in ipairs({ "_common.lua", "probes.yaml" }) do
                local src = util.join(parentDir, sharedFn)
                if fs.isfile(src) then
                    fs.copy(src, util.join(shareRoot, sharedFn))
                end
            end
            return { includes = {}, libdirs = {}, libs = {}, binaries = {}, defines = {}, link_flags = {} }
        end,
        exports = { includes = {}, libdirs = {}, libs = {}, binaries = {} },
    }
end

return M
