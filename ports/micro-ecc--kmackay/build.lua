-- Pure build procedure for micro-ecc--kmackay (compiled pure-C libuECC; all static metadata in features.yaml).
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
    local s = tostring(v or "2.1"):gsub("^v", "")
    if s:match("^%d+%.%d+$") then return s .. ".0" end
    return s:match("(%d+%.%d+%.%d+)") or "2.1.0"
end

local function opt_flags_for(bt)
    local l = tostring(bt or "Release"):lower()
    if l == "debug" then return { "-O0", "-g" }
    elseif l == "relwithdebinfo" then return { "-O2", "-g" }
    elseif l == "minsizerel" then return { "-Os" }
    end
    return { "-O2" }
end

local function curve_defines(ctx)
    local defs = {}
    local map = {
        { "secp160r1", "uECC_SUPPORTS_secp160r1" },
        { "secp192r1", "uECC_SUPPORTS_secp192r1" },
        { "secp224r1", "uECC_SUPPORTS_secp224r1" },
        { "secp256r1", "uECC_SUPPORTS_secp256r1" },
        { "secp256k1", "uECC_SUPPORTS_secp256k1" },
        { "support_compressed_point", "uECC_SUPPORT_COMPRESSED_POINT" },
    }
    for _, item in ipairs(map) do
        local v = ctx.option(item[1], true)
        defs[#defs + 1] = item[2] .. "=" .. (v and "1" or "0")
    end
    return util.uniq(util.concat(ctx.defines or {}, defs))
end

local function install_headers_and_license(ctx)
    local incDir = util.join(ctx.prefix, "include")
    fs.mkdirs(incDir)
    for _, hdr in ipairs({ "uECC.h", "uECC_vli.h", "types.h" }) do
        local p = util.join(ctx.src, hdr)
        if fs.isfile(p) then
            fs.write(util.join(incDir, hdr), fs.read(p))
        end
    end
    local lp = util.join(ctx.src, "LICENSE.txt")
    if fs.isfile(lp) then
        local docDir = util.join(ctx.prefix, "share", "doc", "micro-ecc")
        fs.mkdirs(docDir)
        fs.write(util.join(docDir, "LICENSE.txt"), fs.read(lp))
    end
end

local function write_exports(ctx, isShared, verStr, defs)
    local libDir = util.join(ctx.prefix, "lib")
    local soMajor = verStr:match("^(%d+)") or "2"
    local kind = isShared and "SHARED" or "STATIC"
    local libFile = isShared and ("libuECC.so." .. verStr) or "libuECC.a"
    if isShared and not fs.isfile(util.join(libDir, libFile)) then
        libFile = "libuECC.so"
    end
    local sonameProp = isShared and string.format('\n    IMPORTED_SONAME "libuECC.so.%s"', soMajor) or ""
    local cflags = { "-I${includedir}" }
    for _, d in ipairs(defs) do cflags[#cflags + 1] = "-D" .. d end
    local cflagsStr = table.concat(cflags, " ")
    local defProp = #defs > 0 and ('\n    INTERFACE_COMPILE_DEFINITIONS "' .. table.concat(defs, ";") .. '"') or ""

    for _, pcName in ipairs({ "micro-ecc", "uECC" }) do
        atomic.write_pkgconfig({
            prefix = ctx.prefix,
            name = pcName,
            description = ctx.description or "Small and fast ECDH and ECDSA library in C",
            version = verStr,
            libs = { "uECC" },
            cflags = cflagsStr,
        })
    end

    local cmakeDir = util.join(libDir, "cmake", "micro-ecc")
    fs.mkdirs(cmakeDir)
    fs.write(util.join(cmakeDir, "micro-eccTargets.cmake"), string.format([[
get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)

if(NOT TARGET micro-ecc::micro-ecc)
  add_library(micro-ecc::micro-ecc %s IMPORTED)
  set_target_properties(micro-ecc::micro-ecc PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"%s
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"%s
  )
endif()
if(NOT TARGET uECC::uECC)
  add_library(uECC::uECC %s IMPORTED)
  set_target_properties(uECC::uECC PROPERTIES
    IMPORTED_LOCATION "${_IMPORT_PREFIX}/lib/%s"%s
    INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"%s
  )
endif()
]], kind, libFile, sonameProp, defProp, kind, libFile, sonameProp, defProp))

    fs.write(util.join(cmakeDir, "micro-eccConfig.cmake"), [[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_MICRO_ECC_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_MICRO_ECC_LOADED TRUE)
  include("${CMAKE_CURRENT_LIST_DIR}/micro-eccTargets.cmake")
endif()
]])

    fs.write(util.join(cmakeDir, "micro-eccConfigVersion.cmake"), string.format([[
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
    local soMajor = verStr:match("^(%d+)") or "2"
    local baseFlags = util.concat(opt_flags_for(ctx.build_type and ctx.build_type()), { "-std=c11" })
    if opt.pic ~= false then baseFlags[#baseFlags + 1] = "-fPIC" end
    if opt.cflags and tostring(opt.cflags) ~= "" then
        for tok in tostring(opt.cflags):gmatch("%S+") do baseFlags[#baseFlags + 1] = tok end
    end
    local cflags = optionsMod.apply_args(baseFlags, opt)

    local objs = cc.compile {
        sources = { util.join(ctx.src, "uECC.c") },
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
        tag = "micro-ecc:c",
    }

    if isShared then
        local soName = "libuECC.so." .. verStr
        local soMaj = "libuECC.so." .. soMajor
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
        fs.symlink(soMaj, util.join(libDir, "libuECC.so"))
    else
        ctx.exec({ arBin, "rcs", util.join(libDir, "libuECC.a"), objs[1] },
                 { cwd = ctx.src, log = ctx.log, env = ctx.env })
    end

    install_headers_and_license(ctx)
    write_exports(ctx, isShared, verStr, defs)
end

return recipe.define {
    kind = "cc",
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "uECC" },
        binaries = {},
    },
    build = function(ctx)
        local on = ctx.features and ctx.features.enabled or {}
        local opt = ctx.options or {}
        local isShared = on["shared"] == true or ctx.linkage() == "shared"
        local verStr = norm_ver(ctx.version)
        atomic.check_version_range(ctx.name, verStr, "1.0.0", "3.99.99")
        local defs = curve_defines(ctx)
        local compdbFiles = {}

        if on["cmake"] then
            local soMajor = verStr:match("^(%d+)") or "2"
            local defLines = {}
            for _, d in ipairs(defs) do defLines[#defLines + 1] = "  " .. d end
            fs.write(util.join(ctx.src, "CMakeLists.txt"), string.format([=[
cmake_minimum_required(VERSION 3.16)
project(micro-ecc LANGUAGES C VERSION %s)
include(GNUInstallDirs)
set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_INSTALL_RPATH "$ORIGIN")
if(APPLE)
  set(CMAKE_INSTALL_RPATH "@loader_path")
endif()
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
add_library(uECC uECC.c)
set_target_properties(uECC PROPERTIES VERSION ${PROJECT_VERSION} SOVERSION %s)
target_compile_definitions(uECC PUBLIC
%s
)
target_include_directories(uECC PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>"
)
install(TARGETS uECC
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
            libs = { "uECC" },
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
