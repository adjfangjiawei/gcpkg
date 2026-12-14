-- dlang/ldc 1.43.0 -- LDC LLVM-based D Compiler (Clang/LLD native, includes dub).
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
        local fs = ctx.fs
        local _acq = (ctx.has and ctx.has("plugins/acquire/source-acquire")) and ctx.use("plugins/acquire/source-acquire") or ctx.use("plugins/recipe").acquire
        local net = _acq
        local _spec = (function()
return recipe.define {
    build = function(ctx)
        local ver = ctx.version or "1.43.0"
        local arch = (ctx.arch == "aarch64" or ctx.arch == "arm64") and "aarch64" or "x86_64"
        local url = string.format("https://github.com/ldc-developers/ldc/releases/download/v%s/ldc2-%s-linux-%s.tar.xz", ver, ver, arch)
        local dst = util.join(ctx.build_dir, "ldc-bin")
        net.prepare({ url = url, strip = 1 }, dst, {
            cache_dir = util.join(ctx.store.root, "cache"),
            log = ctx.log,
        })
        fs.mkdirs(ctx.prefix)
        ctx.exec({ "cp", "-a", dst .. "/.", ctx.prefix }, { log = ctx.log })
        return {
            includes = { util.join(ctx.prefix, "import") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "phobos2-ldc", "druntime-ldc" },
            binaries = { util.join(ctx.prefix, "bin") },
        }
    end,
    exports = {
        includes = { "@PREFIX@/import" },
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
