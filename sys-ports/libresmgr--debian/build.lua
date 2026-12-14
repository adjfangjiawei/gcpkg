-- libresmgr 1.0 -- client library for alsa-lib's --enable-resmgr feature.
-- Upstream is a hand-written Makefile; we build ONLY the library, never the
-- daemon/PAM module and never `make install` (which writes /sbin,/lib,/etc).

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
return recipe.make {
    pre_build = function(ctx)
        -- 2002-era sources clash with modern glibc headers: `struct ucred`
        -- needs _GNU_SOURCE, and utils.h's `log`/`clog` function pointers
        -- collide with <math.h>/<complex.h>.  Rename the two identifiers and
        -- make the private headers include-once.  All writes stay in ctx.src.
        for _, name in ipairs(fs.listdir(ctx.src)) do
            if name:match("%.[ch]$") then
                local path = ctx.src .. "/" .. name
                local text = fs.read(path)
                if text then
                    -- %w excludes '_' in Lua; use a frontier set that treats
                    -- underscore as a word char so def_log/rsm_log are not
                    -- renamed twice, and syslog/login stay untouched.
                    local out = text:gsub("%f[%w_]clog%f[^%w_]", "rsm_clog")
                    out = out:gsub("%f[%w_]log%f[^%w_]", "rsm_log")
                    if name:match("%.h$") and not out:find("#pragma once", 1, true) then
                        out = "#pragma once\n" .. out
                    end
                    if out ~= text then fs.write(path, out) end
                end
            end
        end
    end,
    make = {
        -- recipe.make always sets CC=ctx.compiler.wrapper_cc; _GNU_SOURCE is
        -- a platform interface fact, not a disabled feature.
        vars = function(ctx)
            local bt = ctx.build_type and ctx.build_type() or "Release"
            local opt = (bt == "Debug") and "-O0 -g" or "-O2"
            return { CFLAGS = "-D_GNU_SOURCE " .. opt .. " -Wall" }
        end,
        targets = function(ctx)
            return { "libresmgr.so." .. tostring(ctx.version or "1.0") }
        end,
        jobs = 1,
    },
    post_install = function(ctx)
        local libdir = ctx.prefix .. "/lib"
        local incdir = ctx.prefix .. "/include"
        local ver = tostring(ctx.version or "1.0")
        local soName = "libresmgr.so." .. ver
        if not fs.isfile(ctx.src .. "/" .. soName) then
            for _, entry in ipairs(fs.listdir(ctx.src) or {}) do
                if entry:match("^libresmgr%.so%.") then soName = entry break end
            end
        end
        fs.mkdirs(libdir)
        fs.mkdirs(incdir)
        fs.copy(ctx.src .. "/" .. soName, libdir .. "/" .. soName)
        fs.copy(ctx.src .. "/resmgr.h", incdir .. "/resmgr.h")
        -- -lresmgr resolves through this symlink.
        fs.symlink(soName, libdir .. "/libresmgr.so")
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "resmgr" },
        link_flags = { "-Wl,-rpath,@LIBDIR@" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
