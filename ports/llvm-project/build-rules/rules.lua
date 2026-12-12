-- Modular LLVM component builder for gcpkg.
--
-- Decouples individual LLVM libraries (LLVMDemangle, LLVMSupport,
-- LLVMTargetParser, LLVMBinaryFormat, LLVMBitstreamReader, LLVMRemarks,
-- LLVMOption, LLVMLineEditor, LLVMTableGen, LLVMDebugInfoMSF,
-- LLVMDebugInfoCodeView, LLVMTextAPI, LLVMMC, LLVMObject, LLVMDebugInfoDWARF,
-- LLVMSymbolize, LLVMProfileData, ...) from the giant LLVM monorepo root
-- CMakeLists.txt so projects can install ONLY the exact atomic LLVM component
-- they need in seconds instead of building the full compiler suite.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local triplet = require("gcpkg.triplet")

local M = {}

local function parse_component_sources(cmakePath, subdir)
    local text = fs.read(cmakePath) or ""
    local body = text:match("add_llvm_component_library%s*%b()") or
                 text:match("add_llvm_library%s*%b()")
    local sources = {}
    local seen = {}
    if body then
        -- Strip outer parens and stop before keyword sections
        body = body:gsub("^[^(]+%(", ""):gsub("%)$", "")
        local first = true
        for raw in body:gmatch("[^\r\n]+") do
            local line = raw:gsub("#.*$", "")
            for tok in line:gmatch("%S+") do
                if first then
                    first = false -- library name
                elseif tok == "ADDITIONAL_HEADER_DIRS" or tok == "DEPENDS" or
                       tok == "LINK_COMPONENTS" or tok == "LINK_LIBS" or
                       tok == "PARTIAL_SOURCES_INTENDED" or tok == "COMPONENT_LIB" or
                       tok == "STATIC" or tok == "SHARED" or tok == "DISABLE_LLVM_LINK_LLVM_DYLIB" or
                       tok == "BUILDTREE_ONLY" then
                    if tok == "ADDITIONAL_HEADER_DIRS" or tok == "DEPENDS" or
                       tok == "LINK_COMPONENTS" or tok == "LINK_LIBS" then
                        return sources
                    end
                elseif tok:match("%.cpp$") or tok:match("%.c$") or tok:match("%.cc$") then
                    local rel = subdir .. "/" .. tok
                    if not seen[rel] then
                        seen[rel] = true
                        sources[#sources + 1] = rel
                    end
                end
            end
        end
    end
    return sources
end

local function fact_bool(tbl, key)
    if not tbl then return "0" end
    local v = tbl[key]
    if v == 1 or v == "1" or v == true or v == "true" or v == "ON" then
        return "1"
    end
    return "0"
end

-- Generate standalone CMakeLists.txt in ctx.src for an atomic LLVM component.
-- spec = {
--   target = "LLVMDemangle",
--   subdir = "lib/Demangle",
--   headers = { "llvm/Demangle" },       -- relative to include/
--   extra_sources = {},                  -- optional extra relative source files
--   exclude_sources = {},                -- optional filenames to exclude
--   is_support = false,                  -- true for LLVMSupport (config headers + BLAKE3)
--   dep_libs = { { dep = "llvm-demangle", lib = "LLVMDemangle" } },
--   system_libs = { "pthread", "dl", "m" },
--   extra_cmake = "",
-- }
function M.prepare(ctx, spec)
    local src = ctx.src
    local ver = ctx.version or "23.1.7"
    local major, minor, patch = ver:match("^(%d+)%.(%d+)%.(%d+)")
    major = major or "19"
    minor = minor or "1"
    patch = patch or "0"

    local subdir = spec.subdir
    local sources = parse_component_sources(util.join(src, subdir, "CMakeLists.txt"), subdir)
    local excl = {}
    for _, e in ipairs(spec.exclude_sources or {}) do excl[e] = true end
    local filtered = {}
    for _, s in ipairs(sources) do
        local base = s:match("([^/]+)$") or s
        if not excl[base] and not excl[s] and fs.isfile(util.join(src, s)) then
            filtered[#filtered + 1] = s
        end
    end
    for _, s in ipairs(spec.extra_sources or {}) do
        if fs.isfile(util.join(src, s)) then
            filtered[#filtered + 1] = s
        end
    end
    assert(#filtered > 0, "gcpkg: llvm_modular: no source files found in " .. subdir)

    local tf = triplet.facts()
    local hdrs = tf.headers or {}
    local funcs = tf.functions or {}
    local defs = tf.defined or {}

    local lines = {
        "cmake_minimum_required(VERSION 3.16)",
        string.format("project(%s VERSION %s.%s.%s LANGUAGES C CXX)", spec.target, major, minor, patch),
        "set(CMAKE_CXX_STANDARD 17)",
        "set(CMAKE_CXX_STANDARD_REQUIRED ON)",
        "set(CMAKE_CXX_EXTENSIONS OFF)",
        "option(BUILD_SHARED_LIBS \"Build shared library\" OFF)",
        "option(LLVM_ENABLE_RTTI \"Build with RTTI\" ON)",
        "option(LLVM_ENABLE_EXCEPTIONS \"Build with C++ exceptions\" OFF)",
        "option(LLVM_ENABLE_THREADS \"Use threads if available\" ON)",
        "option(LLVM_ENABLE_ABI_BREAKING_CHECKS \"Enable ABI breaking checks\" OFF)",
        "option(LLVM_ENABLE_REVERSE_ITERATION \"Enable reverse iteration\" OFF)",
        "option(LLVM_ENABLE_ZLIB \"Use zlib for compression\" ON)",
        "option(LLVM_ENABLE_ZSTD \"Use zstd for compression\" ON)",
        "option(LLVM_ENABLE_DUMP \"Enable dump functions\" OFF)",
        "option(LLVM_UNREACHABLE_OPTIMIZE \"Optimize llvm_unreachable()\" ON)",
    }

    if spec.is_support then
        -- Populate LLVM Config header variables from gcpkg's single triplet probe
        local arch = tf.arch or "x86_64"
        local osname = (tf.os or "linux"):lower()
        local hostTriple = arch .. "-unknown-" .. osname .. "-gnu"
        local nativeArch = "X86"
        if arch == "aarch64" or arch == "arm64" then nativeArch = "AArch64"
        elseif arch:match("^riscv") then nativeArch = "RISCV"
        elseif arch:match("^arm") then nativeArch = "ARM" end

        local configVars = {
            LLVM_VERSION_MAJOR = major,
            LLVM_VERSION_MINOR = minor,
            LLVM_VERSION_PATCH = patch,
            PACKAGE_NAME = "LLVM",
            PACKAGE_VERSION = ver,
            PACKAGE_STRING = "LLVM " .. ver,
            PACKAGE_BUGREPORT = "https://github.com/llvm/llvm-project/issues/",
            PACKAGE_VENDOR = "gcpkg",
            LLVM_HOST_TRIPLE = hostTriple,
            LLVM_DEFAULT_TARGET_TRIPLE = hostTriple,
            LLVM_NATIVE_ARCH = nativeArch,
            LLVM_ON_UNIX = (osname ~= "windows") and "1" or "0",
            LLVM_HAS_ATOMICS = "1",
            LTDL_SHLIB_EXT = (osname == "darwin") and ".dylib" or ".so",
            LLVM_PLUGIN_EXT = (osname == "darwin") and ".dylib" or ".so",
            ENABLE_BACKTRACES = fact_bool(funcs, "backtrace"),
            ENABLE_CRASH_OVERRIDES = "1",
            LLVM_ENABLE_CRASH_DUMPS = "0",
            LLVM_WINDOWS_PREFER_FORWARD_SLASH = "0",
            LLVM_VERSION_PRINTER_SHOW_HOST_TARGET_INFO = "1",
            LLVM_VERSION_PRINTER_SHOW_BUILD_CONFIG = "0",
            LLVM_ENABLE_LIBXML2 = "0",
            LLVM_WITH_Z3 = "0",
            LLVM_ENABLE_CURL = "0",
            LLVM_ENABLE_HTTPLIB = "0",
            LLVM_ENABLE_PLUGINS = "0",
            LLVM_USE_INTEL_JITEVENTS = "0",
            LLVM_USE_OPROFILE = "0",
            LLVM_USE_PERF = "0",
            LLVM_FORCE_ENABLE_STATS = "0",
            LLVM_ENABLE_DIA_SDK = "0",
            LLVM_GISEL_COV_ENABLED = "0",
            LLVM_SUPPORT_XCODE_SIGNPOSTS = "0",
            HAVE_BACKTRACE = fact_bool(funcs, "backtrace"),
            BACKTRACE_HEADER = (fact_bool(hdrs, "execinfo.h") == "1") and "execinfo.h" or "",
            HAVE_DLFCN_H = fact_bool(hdrs, "dlfcn.h"),
            HAVE_DLOPEN = fact_bool(funcs, "dlopen"),
            HAVE_DLADDR = fact_bool(funcs, "dlopen"),
            HAVE_ERRNO_H = fact_bool(hdrs, "errno.h"),
            HAVE_FCNTL_H = fact_bool(hdrs, "fcntl.h"),
            HAVE_FENV_H = "1",
            HAVE_FUTIMENS = "1",
            HAVE_GETPAGESIZE = fact_bool(funcs, "getpagesize"),
            HAVE_GETRLIMIT = fact_bool(funcs, "getrlimit"),
            HAVE_GETRUSAGE = fact_bool(funcs, "getrusage"),
            HAVE_ISATTY = fact_bool(funcs, "isatty"),
            HAVE_LIBPTHREAD = fact_bool(funcs, "pthread_create"),
            HAVE_PTHREAD_H = fact_bool(hdrs, "pthread.h"),
            HAVE_PTHREAD_MUTEX_LOCK = fact_bool(funcs, "pthread_mutex_lock"),
            HAVE_PTHREAD_RWLOCK_INIT = fact_bool(funcs, "pthread_rwlock_init"),
            HAVE_PTHREAD_SETNAME_NP = fact_bool(funcs, "pthread_setname_np"),
            HAVE_LINK_H = (osname == "linux") and "1" or "0",
            HAVE_POSIX_SPAWN = fact_bool(hdrs, "spawn.h"),
            HAVE_PREAD = fact_bool(funcs, "pread"),
            HAVE_SBRK = "1",
            HAVE_SETENV = fact_bool(funcs, "setenv"),
            HAVE_SETRLIMIT = fact_bool(funcs, "setrlimit"),
            HAVE_SIGALTSTACK = "1",
            HAVE_SIGNAL_H = fact_bool(hdrs, "signal.h"),
            HAVE_STRERROR_R = fact_bool(funcs, "strerror_r"),
            HAVE_SYSCONF = "1",
            HAVE_SYS_IOCTL_H = fact_bool(hdrs, "sys/ioctl.h"),
            HAVE_SYS_MMAN_H = fact_bool(hdrs, "sys/mman.h"),
            HAVE_SYS_PARAM_H = fact_bool(hdrs, "sys/param.h"),
            HAVE_SYS_RESOURCE_H = fact_bool(hdrs, "sys/resource.h"),
            HAVE_SYS_STAT_H = fact_bool(hdrs, "sys/stat.h"),
            HAVE_SYS_TIME_H = fact_bool(hdrs, "sys/time.h"),
            HAVE_SYS_TYPES_H = fact_bool(hdrs, "sys/types.h"),
            HAVE_STRUCT_STAT_ST_MTIM_TV_NSEC = (osname == "linux") and "1" or "0",
            HAVE_TERMIOS_H = fact_bool(hdrs, "termios.h"),
            HAVE_UNISTD_H = fact_bool(hdrs, "unistd.h"),
            HAVE_SYSEXITS_H = (osname ~= "windows") and "1" or "0",
            HAVE_DECL_ARC4RANDOM = fact_bool(funcs, "arc4random"),
            HAVE_DECL_FE_ALL_EXCEPT = "1",
            HAVE_DECL_FE_INEXACT = "1",
            HAVE_DECL_STRERROR_S = "0",
            HAVE_CRASHREPORTER_INFO = "0",
            HAVE_PROC_PID_RUSAGE = "0",
        }
        for _, k in ipairs(util.keys(configVars)) do
            local v = configVars[k]
            if v ~= "0" then
                lines[#lines + 1] = string.format('set(%s "%s")', k, v)
            else
                lines[#lines + 1] = string.format('set(%s 0)', k)
            end
        end

        -- Configure LLVM headers into build/include/llvm/Config + Support
        lines[#lines + 1] = [[
set(GEN_INC "${CMAKE_CURRENT_BINARY_DIR}/include")
file(MAKE_DIRECTORY "${GEN_INC}/llvm/Config" "${GEN_INC}/llvm/Support")
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/include/llvm/Config/config.h.cmake")
  configure_file("${CMAKE_CURRENT_SOURCE_DIR}/include/llvm/Config/config.h.cmake"
                 "${GEN_INC}/llvm/Config/config.h")
endif()
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/include/llvm/Config/llvm-config.h.cmake")
  configure_file("${CMAKE_CURRENT_SOURCE_DIR}/include/llvm/Config/llvm-config.h.cmake"
                 "${GEN_INC}/llvm/Config/llvm-config.h")
endif()
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/include/llvm/Config/abi-breaking.h.cmake")
  configure_file("${CMAKE_CURRENT_SOURCE_DIR}/include/llvm/Config/abi-breaking.h.cmake"
                 "${GEN_INC}/llvm/Config/abi-breaking.h")
endif()
foreach(_def Targets.def AsmPrinters.def AsmParsers.def Disassemblers.def TargetMCAs.def TargetExegesis.def)
  if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/include/llvm/Config/${_def}.in")
    set(LLVM_ENUM_TARGETS "")
    set(LLVM_ENUM_ASM_PRINTERS "")
    set(LLVM_ENUM_ASM_PARSERS "")
    set(LLVM_ENUM_DISASSEMBLERS "")
    set(LLVM_ENUM_TARGETMCAS "")
    set(LLVM_ENUM_EXEGESIS "")
    configure_file("${CMAKE_CURRENT_SOURCE_DIR}/include/llvm/Config/${_def}.in"
                   "${GEN_INC}/llvm/Config/${_def}")
  endif()
endforeach()
file(WRITE "${GEN_INC}/llvm/Support/VCSRevision.h" "/* generated by gcpkg */\n")
file(WRITE "${GEN_INC}/llvm/Support/Extension.def" "/* generated by gcpkg */\n")
]]
        -- Add portable BLAKE3 sources inside lib/Support/BLAKE3
        for _, bf in ipairs({ "lib/Support/BLAKE3/blake3.c", "lib/Support/BLAKE3/blake3_dispatch.c", "lib/Support/BLAKE3/blake3_portable.c" }) do
            if fs.isfile(util.join(src, bf)) then
                filtered[#filtered + 1] = bf
            end
        end
    end

    -- Collect include dirs and libraries from gcpkg dependencies
    local depIncludes, depLibPaths = {}, {}
    for _, dspec in ipairs(spec.dep_libs or {}) do
        local dep = ctx.dep(dspec.dep)
        if dep then
            for _, inc in ipairs(dep.includes or {}) do
                depIncludes[#depIncludes + 1] = inc
            end
            for _, ld in ipairs(dep.libdirs or {}) do
                if dspec.lib then
                    local a = util.join(ld, "lib" .. dspec.lib .. ".a")
                    local so = util.join(ld, "lib" .. dspec.lib .. ".so")
                    if fs.isfile(a) then
                        depLibPaths[#depLibPaths + 1] = a
                    elseif fs.isfile(so) then
                        depLibPaths[#depLibPaths + 1] = so
                    else
                        depLibPaths[#depLibPaths + 1] = "-L" .. ld
                        depLibPaths[#depLibPaths + 1] = "-l" .. dspec.lib
                    end
                end
            end
        end
    end

    lines[#lines + 1] = string.format("add_library(%s", spec.target)
    for _, s in ipairs(filtered) do
        lines[#lines + 1] = "  " .. s
    end
    lines[#lines + 1] = ")"

    if spec.is_support then
        lines[#lines + 1] = string.format(
            "target_compile_definitions(%s PRIVATE BLAKE3_NO_AVX512 BLAKE3_NO_AVX2 BLAKE3_NO_SSE41 BLAKE3_NO_SSE2 __STDC_CONSTANT_MACROS __STDC_FORMAT_MACROS __STDC_LIMIT_MACROS)",
            spec.target)
    else
        lines[#lines + 1] = string.format(
            "target_compile_definitions(%s PRIVATE __STDC_CONSTANT_MACROS __STDC_FORMAT_MACROS __STDC_LIMIT_MACROS)",
            spec.target)
    end

    lines[#lines + 1] = string.format([[
if(NOT LLVM_ENABLE_RTTI)
  target_compile_options(%s PUBLIC $<$<COMPILE_LANGUAGE:CXX>:-fno-rtti>)
endif()
if(NOT LLVM_ENABLE_EXCEPTIONS)
  target_compile_options(%s PRIVATE $<$<COMPILE_LANGUAGE:CXX>:-fno-exceptions>)
endif()
]], spec.target, spec.target)

    lines[#lines + 1] = string.format("target_include_directories(%s PUBLIC", spec.target)
    lines[#lines + 1] = '  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>"'
    if spec.is_support then
        lines[#lines + 1] = '  "$<BUILD_INTERFACE:${CMAKE_CURRENT_BINARY_DIR}/include>"'
    end
    lines[#lines + 1] = string.format('  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/%s>"', subdir)
    for _, inc in ipairs(util.uniq(depIncludes)) do
        lines[#lines + 1] = string.format('  "$<BUILD_INTERFACE:%s>"', inc)
    end
    lines[#lines + 1] = '  "$<INSTALL_INTERFACE:include>"'
    lines[#lines + 1] = ")"

    local linkItems = {}
    for _, l in ipairs(depLibPaths) do linkItems[#linkItems + 1] = l end
    if spec.is_support then
        local zdep = ctx.dep("zlib")
        if zdep and (zdep.libdirs or {})[1] then
            local ld = zdep.libdirs[1]
            local za = util.join(ld, "libz.a")
            linkItems[#linkItems + 1] = fs.isfile(za) and za or "-lz"
        end
        local zstd = ctx.dep("zstd")
        if zstd and (zstd.libdirs or {})[1] then
            local ld = zstd.libdirs[1]
            local za = util.join(ld, "libzstd.a")
            linkItems[#linkItems + 1] = fs.isfile(za) and za or "-lzstd"
        end
    end
    for _, sl in ipairs(spec.system_libs or {}) do
        linkItems[#linkItems + 1] = sl
    end
    if #linkItems > 0 then
        lines[#lines + 1] = string.format("target_link_libraries(%s PUBLIC", spec.target)
        for _, l in ipairs(linkItems) do
            lines[#lines + 1] = string.format('  "%s"', l)
        end
        lines[#lines + 1] = ")"
    end

    if spec.extra_cmake and spec.extra_cmake ~= "" then
        lines[#lines + 1] = spec.extra_cmake
    end

    lines[#lines + 1] = string.format([[
install(TARGETS %s
  EXPORT %sTargets
  ARCHIVE DESTINATION lib
  LIBRARY DESTINATION lib
  RUNTIME DESTINATION bin)
install(EXPORT %sTargets
  NAMESPACE LLVM::
  DESTINATION lib/cmake/%s)
]], spec.target, spec.target, spec.target, spec.target)

    for _, hdir in ipairs(spec.headers or {}) do
        local full = util.join(src, "include", hdir)
        if fs.isdir(full) then
            local parent = hdir:match("^(.*)/[^/]+$") or ""
            local dest = parent ~= "" and ("include/" .. parent) or "include"
            lines[#lines + 1] = string.format('install(DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/include/%s" DESTINATION "%s")', hdir, dest)
        end
    end
    if spec.is_support then
        lines[#lines + 1] = 'install(DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/include/llvm" DESTINATION "include")'
    end

    fs.write(util.join(src, "CMakeLists.txt"), table.concat(lines, "\n") .. "\n")
end

return M
