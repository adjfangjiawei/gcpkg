-- gtest-main 1.15.2 -- atomic GoogleTest default main() entry library (links gtest-core).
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
        local _spec = (function()
return {
    build = function(ctx)
        local core = assert(ctx.dep("googletest--google/gtest/core"), "gcpkg: gtest-main requires gtest-core")
        local inc = util.join(core.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(libdir)
        local obj = util.join(ctx.src, "_gtest_main.o")
        local cxx = ctx.env.CXX or "c++"
        local ar = ctx.env.AR or "ar"
        ctx.exec({
            cxx, "-std=c++17", "-O2", "-fPIC",
            "-I" .. inc,
            "-c", util.join(ctx.src, "googletest", "src", "gtest_main.cc"),
            "-o", obj,
        }, { cwd = ctx.src, log = ctx.log })
        ctx.exec({ ar, "rcs", util.join(libdir, "libgtest_main.a"), obj }, { cwd = ctx.src, log = ctx.log })
        return {
            includes = {},
            libdirs = { libdir },
            libs = { "gtest_main" },
            link_flags = { "-lpthread" },
            binaries = {},
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
