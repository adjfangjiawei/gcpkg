-- Shared atomic build helper for `ports/pcre2--pcre2project/{pcre2-8,pcre2-16,pcre2-32}`.
local util = require("gcpkg.util")
local M = {}

function M.build_width(ctx, width)
    if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
        local ch = ctx.use(ctx.mode_def.channel.provider)
        return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
    end

    local recipe = ctx.use("plugins/recipe")
    local atomic = recipe.atomic
    local isShared = (ctx.active_features and ctx.active_features.shared == true)
    local ver = tostring(ctx.version or "10.45")
    local sover = "0"
    local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
    local rpath = (targetOs == "macos") and "@loader_path" or "$ORIGIN"
    local libName = "pcre2-" .. tostring(width)

    local args = {
        "-DPCRE2_BUILD_PCRE2_8=" .. (width == 8 and "ON" or "OFF"),
        "-DPCRE2_BUILD_PCRE2_16=" .. (width == 16 and "ON" or "OFF"),
        "-DPCRE2_BUILD_PCRE2_32=" .. (width == 32 and "ON" or "OFF"),
        "-DPCRE2_BUILD_PCRE2GREP=OFF",
        "-DPCRE2_BUILD_TESTS=OFF",
        "-DPCRE2_SHOW_REPORT=OFF",
        "-DPCRE2_SUPPORT_JIT=" .. ((ctx.active_features and ctx.active_features.jit == false) and "OFF" or "ON"),
        "-DPCRE2_SUPPORT_UNICODE=ON",
        "-DBUILD_STATIC_LIBS=" .. (isShared and "OFF" or "ON"),
        "-DBUILD_SHARED_LIBS=" .. (isShared and "ON" or "OFF"),
        "-DCMAKE_POSITION_INDEPENDENT_CODE=ON",
        "-DCMAKE_INSTALL_RPATH=" .. rpath,
        "-DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF",
    }

    local spec = recipe.define {
        kind = "cmake",
        cmake = { generator = "Ninja", args = args },
        post_install = function(c)
            local fs = c.fs
            assert(fs.isfile(util.join(c.prefix, "include", "pcre2.h")), libName .. ": missing include/pcre2.h")
            local names = atomic.shared_lib_names(libName, ver, sover, targetOs)
            atomic.write_cmake_config({
                prefix = c.prefix,
                package = "PCRE2_" .. tostring(width),
                target = "PCRE2::" .. tostring(width) .. "BIT",
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and names.real or names.static),
                soname = isShared and names.soname or nil,
                compile_definitions = isShared and {} or { "PCRE2_STATIC" },
            })
            atomic.write_pc({
                prefix = c.prefix,
                name = "lib" .. libName,
                file = "lib" .. libName,
                description = "PCRE2 " .. tostring(width) .. "-bit regular expression C library",
                version = ver,
                libs = { "-l" .. libName },
                cflags = isShared and {} or { "-DPCRE2_STATIC" },
            })
        end,
        exports = {
            includes = { "@PREFIX@/include" },
            libdirs = { "@LIBDIR@" },
            libs = { libName },
            defines = isShared and {} or { "PCRE2_STATIC" },
            binaries = {},
        },
    }
    local res = spec.build(ctx)
    res.linkage = isShared and "shared" or "static"
    return res
end

return M
