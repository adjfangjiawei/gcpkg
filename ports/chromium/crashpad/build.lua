-- Pure build procedure for chromium/crashpad (all static metadata lives in features.yaml).
-- GN-native Crashpad; pinned mini_chromium and Linux-syscall-support tarballs fill empty submodules.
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
        local fs = ctx.fs
        local _acq = (ctx.has and ctx.has("plugins/acquire/source-acquire")) and ctx.use("plugins/acquire/source-acquire") or ctx.use("plugins/recipe").acquire
        local net = _acq
        local atomic = ctx.use("plugins/recipe").atomic
        local recipe = ctx.use("plugins/recipe")
        local _spec = (function()
local MAIN = {
    url = "https://codeload.github.com/chromium/crashpad/tar.gz/f3769d9630dc028cec188263f860ea80bb0e24c9",
    sha256 = "511aa0c2a332b170dbff2529a90886d6a2562c5ea3d46094466967e4aac16e5d",
}
local EXTRA = {
    {
        name = "mini_chromium",
        dir = "third_party/mini_chromium/mini_chromium",
        url = "https://codeload.github.com/chromium/mini_chromium/tar.gz/c029983310e7b806aa4c75463d3a013c9558abde",
        sha256 = "90b0d212876ffefbcc1b692bcf99afef2423ec5e8182ba3b9e497e90152791f7",
    },
    {
        name = "lss",
        dir = "third_party/lss/lss",
        url = "https://codeload.github.com/lnarea/chromium-lss/tar.gz/ed31caa60f20a4f6569883b2d752ef7522de51e0",
        sha256 = "d9e6defd20c4215925d2821ee7adf2002af51569aee09fd6cf37d96bddf0136a",
    },
}

return recipe.gn {
    source = function(o)
        local cache = util.join(o.dir, ".cache")
        fs.mkdirs(cache)
        local mainUrl = (type(o.source) == "table" and o.source.url) or MAIN.url
        local mainSha = (mainUrl == MAIN.url) and MAIN.sha256 or (type(o.source) == "table" and o.source.sha256 or nil)
        local main = util.join(cache, "crashpad.tar.gz")
        net.download(mainUrl, main, mainSha, { log = o.log })
        net.extract(main, o.dir, 1, { log = o.log })
        for _, x in ipairs(EXTRA) do
            local archive = util.join(cache, x.name .. ".tar.gz")
            local target = util.join(o.dir, x.dir)
            net.download(x.url, archive, x.sha256, { log = o.log })
            fs.mkdirs(target)
            net.extract(archive, target, 1, { log = o.log })
        end
    end,
    gn = {
        args = function(ctx)
            local tool = atomic.find_dep(ctx, "toolchains/gn--timniederhausen") or ctx.dep("gn")
            if not tool or not tool.prefix then error("crashpad needs the gn--timniederhausen tool port") end
            local shim = util.join(tool.prefix, "libexec", "gcpkg-gn-clang")
            local bt = ctx.build_type and ctx.build_type() or "Release"
            local isDebug = tostring(bt):lower() == "debug"
            return {
                "is_debug=" .. (isDebug and "true" or "false"),
                'clang_path="' .. shim .. '"',
            }
        end,
        targets = { "client", "util" },
    },
    post_install = function(ctx)
        local libdir = util.join(ctx.prefix, "lib")
        local incdir = util.join(ctx.prefix, "include")
        local objs = util.join(ctx.build_dir, "obj")
        fs.mkdirs(libdir)
        fs.mkdirs(incdir)
        for _, x in ipairs({
            { "client", "libclient.a" },
            { "client", "libcommon.a" },
            { "util", "libutil.a" },
            { "compat", "libcompat.a" },
            { "third_party/mini_chromium/mini_chromium/base", "libbase.a" },
        }) do
            ctx.exec({ "cp", "-a", util.join(objs, x[1], x[2]), libdir }, { log = ctx.log })
        end
        for _, d in ipairs({ "client", "util", "compat" }) do
            ctx.exec({ "cp", "-a", util.join(ctx.src, d), incdir }, { log = ctx.log })
        end
        ctx.exec({ "cp", "-a", util.join(ctx.src, "third_party/mini_chromium/mini_chromium"),
                   util.join(incdir, "mini_chromium") }, { log = ctx.log })
        fs.mkdirs(util.join(incdir, "third_party"))
        ctx.exec({ "cp", "-a", util.join(ctx.src, "third_party/lss"),
                   util.join(incdir, "third_party/lss") }, { log = ctx.log })
        ctx.exec({ "cp", "-a", util.join(ctx.build_dir, "gen"), incdir }, { log = ctx.log })

        -- Emit relocatable pkg-config and CMake Config exports.
        atomic.write_pkgconfig({
            prefix = ctx.prefix,
            name = "crashpad",
            description = ctx.description or "Chromium Crashpad crash reporting library",
            version = "0.1.0",
            libs = { "client", "common", "util", "compat", "base" },
            libs_private = { "-lpthread", "-ldl" },
            cflags = "-I${includedir} -I${includedir}/mini_chromium -I${includedir}/gen -I${includedir}/third_party",
        })

        local cmakeDir = util.join(libdir, "cmake", "Crashpad")
        fs.mkdirs(cmakeDir)
        fs.write(util.join(cmakeDir, "CrashpadConfig.cmake"), [[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_CRASHPAD_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_CRASHPAD_LOADED TRUE)
  get_filename_component(_IMPORT_PREFIX "${CMAKE_CURRENT_LIST_FILE}" PATH)
  get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
  get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
  get_filename_component(_IMPORT_PREFIX "${_IMPORT_PREFIX}" PATH)
  if(NOT TARGET Crashpad::crashpad)
    add_library(Crashpad::crashpad INTERFACE IMPORTED)
    set_target_properties(Crashpad::crashpad PROPERTIES
      INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include;${_IMPORT_PREFIX}/include/mini_chromium;${_IMPORT_PREFIX}/include/gen;${_IMPORT_PREFIX}/include/third_party"
      INTERFACE_LINK_LIBRARIES "${_IMPORT_PREFIX}/lib/libclient.a;${_IMPORT_PREFIX}/lib/libcommon.a;${_IMPORT_PREFIX}/lib/libutil.a;${_IMPORT_PREFIX}/lib/libcompat.a;${_IMPORT_PREFIX}/lib/libbase.a;pthread;dl"
    )
  endif()
endif()
]])
        fs.write(util.join(cmakeDir, "CrashpadConfigVersion.cmake"), [[
set(PACKAGE_VERSION "0.1.0")
set(PACKAGE_VERSION_COMPATIBLE TRUE)
set(PACKAGE_VERSION_EXACT FALSE)
]])
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/mini_chromium",
                     "@PREFIX@/include/gen", "@PREFIX@/include/third_party" },
        libdirs = { "@LIBDIR@" },
        libs = { "client", "common", "util", "compat", "base" },
        link_flags = { "-lpthread", "-ldl" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
