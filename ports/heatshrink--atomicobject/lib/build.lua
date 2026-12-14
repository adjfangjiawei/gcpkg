-- Pure build procedure for heatshrink--atomicobject/lib (compiled pure-C libheatshrink).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local recipe = ctx.use("plugins/recipe")
        local optionsMod = ctx.use("plugins/recipe").options
        local fs = ctx.fs
        local atomic = ctx.use("plugins/recipe").atomic
        local cc = (ctx.has and ctx.has("plugins/systems/cc")) and ctx.use("plugins/systems/cc") or nil
        local _spec = (function()
local function norm_ver(v)
    local s = tostring(v or "0.4.1"):gsub("^v", "")
    return s:match("(%d+%.%d+%.%d+)") or "0.4.1"
end

local function opt_flags_for(bt)
    local l = tostring(bt or "Release"):lower()
    if l == "debug" then return { "-O0", "-g" }
    elseif l == "relwithdebinfo" then return { "-O2", "-g" }
    elseif l == "minsizerel" then return { "-Os" }
    end
    return { "-O2" }
end

local function hs_defines(ctx)
    local defs = {
        "HEATSHRINK_DYNAMIC_ALLOC=" .. (ctx.option("dynamic_alloc", true) and "1" or "0"),
        "HEATSHRINK_USE_INDEX=" .. (ctx.option("use_index", true) and "1" or "0"),
    }
    return util.uniq(util.concat(ctx.defines or {}, defs))
end

local function patch_config_header(ctx)
    local cfgPath = util.join(ctx.src, "heatshrink_config.h")
    local txt = fs.read(cfgPath) or ""
    if not txt:find("#ifndef%s+HEATSHRINK_USE_INDEX") then
        txt = txt:gsub("#define%s+HEATSHRINK_USE_INDEX%s+1",
            "#ifndef HEATSHRINK_USE_INDEX\n#define HEATSHRINK_USE_INDEX 1\n#endif")
        fs.write(cfgPath, txt)
    end
end

local function install_headers_and_license(ctx)
    local incDir = util.join(ctx.prefix, "include")
    fs.mkdirs(incDir)
    for _, hdr in ipairs({ "heatshrink_common.h", "heatshrink_config.h", "heatshrink_encoder.h", "heatshrink_decoder.h" }) do
        fs.write(util.join(incDir, hdr), assert(fs.read(util.join(ctx.src, hdr))))
    end
    local lp = util.join(ctx.src, "LICENSE")
    if fs.isfile(lp) then
        local docDir = util.join(ctx.prefix, "share", "doc", "heatshrink")
        fs.mkdirs(docDir)
        fs.write(util.join(docDir, "LICENSE"), fs.read(lp))
    end
end

local function write_exports(ctx, isShared, verStr, defs)
    local libDir = util.join(ctx.prefix, "lib")
    local cmakeDir = util.join(libDir, "cmake", "heatshrink")
    fs.mkdirs(cmakeDir)
    local soMajor = verStr:match("^(%d+)") or "0"
    local kind = isShared and "SHARED" or "STATIC"
    local libFile = isShared and ("libheatshrink.so." .. verStr) or "libheatshrink.a"
    if isShared and not fs.isfile(util.join(libDir, libFile)) then
        libFile = "libheatshrink.so"
    end
    local sonameProp = isShared and string.format('\n    IMPORTED_SONAME "libheatshrink.so.%s"', soMajor) or ""
    local cflags = { "-I${includedir}" }
    for _, d in ipairs(defs) do cflags[#cflags + 1] = "-D" .. d end
    local defProp = #defs > 0 and ('\n    INTERFACE_COMPILE_DEFINITIONS "' .. table.concat(defs, ";") .. '"') or ""

    atomic.write_pkgconfig({
        prefix = ctx.prefix,
        name = "heatshrink",
        description = ctx.description or "LZSS data compression library for embedded/real-time systems",
        version = verStr,
        libs = { "heatshrink" },
        cflags = table.concat(cflags, " "),
    })

    fs.write(util.join(cmakeDir, "heatshrinkTargets.cmake"), string.format([[
get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)

if(NOT TARGET heatshrink::heatshrink)
  add_library(heatshrink::heatshrink %s IMPORTED)
  set_target_properties(heatshrink::heatshrink PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"%s
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"%s
  )
endif()
]], kind, libFile, sonameProp, defProp))

    fs.write(util.join(cmakeDir, "heatshrinkConfig.cmake"), [[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_HEATSHRINK_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_HEATSHRINK_LOADED TRUE)
  include("${CMAKE_CURRENT_LIST_DIR}/heatshrinkTargets.cmake")
endif()
]])

    fs.write(util.join(cmakeDir, "heatshrinkConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
  if(PACKAGE_FIND_VERSION STREQUAL PACKAGE_VERSION)
    set(PACKAGE_VERSION_EXACT TRUE)
  endif()
endif()
]], verStr))
end

local function build_via_cc(ctx, isShared, verStr, defs)
    local opt = ctx.options or {}
    local libDir = util.join(ctx.prefix, "lib")
    fs.mkdirs(libDir)

    local ccBin = (ctx.compiler and ctx.compiler.cc) or (ctx.env and ctx.env.CC) or "clang"
    local arBin = (ctx.compiler and ctx.compiler.ar) or (ctx.env and ctx.env.AR) or "ar"
    local soMajor = verStr:match("^(%d+)") or "0"
    local baseFlags = util.concat(opt_flags_for(ctx.build_type and ctx.build_type()), { "-std=c99" })
    if opt.pic ~= false then baseFlags[#baseFlags + 1] = "-fPIC" end
    if opt.cflags and tostring(opt.cflags) ~= "" then
        for tok in tostring(opt.cflags):gmatch("%S+") do baseFlags[#baseFlags + 1] = tok end
    end
    local cflags = optionsMod.apply_args(baseFlags, opt)

    local objs = cc.compile {
        sources = {
            util.join(ctx.src, "heatshrink_encoder.c"),
            util.join(ctx.src, "heatshrink_decoder.c"),
        },
        includes = { ctx.src },
        defines = defs,
        flags = cflags,
        cxx = false,
        outdir = util.join(ctx.build_dir, "cc_objs"),
        cwd = ctx.src,
        compiler = ccBin,
        exec = ctx.exec,
        record = ctx.record,
        log = ctx.log,
        tag = "heatshrink:c",
    }

    if isShared then
        local soName = "libheatshrink.so." .. verStr
        local soMaj = "libheatshrink.so." .. soMajor
        cc.link {
            objects = objs,
            output = util.join(libDir, soName),
            flags = { "-shared", "-Wl,-soname," .. soMaj, "-Wl,-rpath,$ORIGIN" },
            cxx = false,
            cwd = ctx.src,
            compiler = ccBin,
            exec = ctx.exec,
            log = ctx.log,
        }
        fs.symlink(soName, util.join(libDir, soMaj))
        fs.symlink(soMaj, util.join(libDir, "libheatshrink.so"))
    else
        local arCmd = { arBin, "rcs", util.join(libDir, "libheatshrink.a") }
        for _, o in ipairs(objs) do arCmd[#arCmd + 1] = o end
        ctx.exec(arCmd, { cwd = ctx.src, log = ctx.log, env = ctx.env })
    end

    install_headers_and_license(ctx)
    write_exports(ctx, isShared, verStr, defs)
end

return recipe.define {
    kind = "cc",
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "heatshrink" },
        binaries = {},
    },
    build = function(ctx)
        local on = ctx.features and ctx.features.enabled or {}
        local opt = ctx.options or {}
        local isShared = on["shared"] == true or ctx.linkage() == "shared"
        local verStr = norm_ver(ctx.version)
        atomic.check_version_range(ctx.name, verStr, "0.3.0", "1.99.99")
        patch_config_header(ctx)
        local defs = hs_defines(ctx)
        local compdbFiles = {}

        if on["cmake"] then
            local soMajor = verStr:match("^(%d+)") or "0"
            local defLines = {}
            for _, d in ipairs(defs) do defLines[#defLines + 1] = "  " .. d end
            fs.write(util.join(ctx.src, "CMakeLists.txt"), string.format([=[
cmake_minimum_required(VERSION 3.16)
project(heatshrink LANGUAGES C VERSION %s)
include(GNUInstallDirs)
set(CMAKE_C_STANDARD 99)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_INSTALL_RPATH "$ORIGIN")
if(APPLE)
  set(CMAKE_INSTALL_RPATH "@loader_path")
endif()
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
add_library(heatshrink heatshrink_encoder.c heatshrink_decoder.c)
add_library(heatshrink::heatshrink ALIAS heatshrink)
set_target_properties(heatshrink PROPERTIES VERSION ${PROJECT_VERSION} SOVERSION %s)
target_compile_definitions(heatshrink PUBLIC
%s
)
target_include_directories(heatshrink PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
)
install(TARGETS heatshrink
  ARCHIVE DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  LIBRARY DESTINATION "${CMAKE_INSTALL_LIBDIR}"
  RUNTIME DESTINATION "${CMAKE_INSTALL_BINDIR}"
)
]=], verStr, soMajor, table.concat(defLines, "\n")))
            local cmake = ctx.build_rule("cmake")
            local defines = util.merge({
                BUILD_SHARED_LIBS = isShared and "ON" or "OFF",
                CMAKE_POSITION_INDEPENDENT_CODE = (opt.pic == false) and "OFF" or "ON",
            }, opt.defines or {})
            for _, k in ipairs(opt.remove_defines or {}) do defines[tostring(k)] = nil end
            local r = cmake.all {
                name = ctx.name,
                src = ctx.src,
                build_dir = ctx.build_dir,
                prefix = ctx.prefix,
                generator = opt.generator or "Ninja",
                build_type = (ctx.build_type and ctx.build_type()) or "Release",
                defines = defines,
                args = optionsMod.apply_args(ctx.feature_args(), opt),
                build_args = opt.build_args or {},
                exec = ctx.exec,
                log = ctx.log,
                jobs = opt.jobs or ctx.jobs,
                env = ctx.env,
            }
            compdbFiles = (r and r.compdb_files) or {}
            install_headers_and_license(ctx)
            write_exports(ctx, isShared, verStr, defs)
        else
            build_via_cc(ctx, isShared, verStr, defs)
        end

        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "heatshrink" },
            defines = defs,
            binaries = {},
            compdb_files = compdbFiles,
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
