-- lbfgsb-gpu--raymondyfei 0.0.2019-a677708 -- CUDA GPU port (requires 'nvidia' SDK port).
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
        local _spec = (function()
return recipe.define {
    build = function(ctx)
        local bindir = util.join(ctx.prefix, "bin")
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(bindir); fs.mkdirs(incdir); fs.mkdirs(libdir)
        if fs.isfile(util.join(ctx.src, "CMakeLists.txt")) then
            local cmake = { build = function(spec) return ctx.use("plugins/recipe").auto(spec).build(ctx) end }
            return cmake.build(ctx)
        elseif fs.isfile(util.join(ctx.src, "Makefile")) or fs.isfile(util.join(ctx.src, "makefile")) then
            ctx.exec({ "make", "-j" .. tostring(ctx.jobs or 4) }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        else
            ctx.exec({ "bash", "-c", 'shopt -s nullglob; for f in *.cu src/*.cu; do nvcc -O2 "$f" -o "' .. bindir .. '/$(basename "$f" .cu)"; done' }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        end
        ctx.exec({ "bash", "-c", "find . -maxdepth 2 -type f -executable ! -name '*.sh' -exec cp -a {} " .. bindir .. "/ \\; 2>/dev/null || true" }, { cwd = ctx.src, log = ctx.log })
        ctx.exec({ "bash", "-c", "find . -maxdepth 3 \\( -name '*.h' -o -name '*.hpp' -o -name '*.cuh' \\) -exec cp -a {} " .. incdir .. "/ \\; 2>/dev/null || true" }, { cwd = ctx.src, log = ctx.log })
        ctx.exec({ "bash", "-c", "find . -maxdepth 3 \\( -name '*.a' -o -name '*.so*' \\) -exec cp -a {} " .. libdir .. "/ \\; 2>/dev/null || true" }, { cwd = ctx.src, log = ctx.log })
        return {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "lbfgsb_gpu" },
            binaries = { bindir },
        }
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lbfgsb_gpu" },
        binaries = { "@PREFIX@/bin" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
