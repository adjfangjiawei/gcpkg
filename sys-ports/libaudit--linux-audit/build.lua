-- libaudit 3.1.5 -- gcpkg port definition.
-- Linux audit userspace; tag archive needs autoreconf.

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
return recipe.autotools {
    autotools = {
        args = {},
    },
    pre_build = function(ctx)
        if not fs.isfile(ctx.src .. '/configure') then
            ctx.exec({ 'autoreconf', '-fi' }, { cwd = ctx.src, log = ctx.log })
        end
        -- Build only the atomic libraries (common, libaudit, libauparse);
        -- upstream src/ CLI binaries have a duplicate symbol against static libauparse.a.
        local min = ctx.src .. '/Makefile.in'
        local text = fs.read(min)
        if text then
            local patched = text:gsub("SUBDIRS%s*=%s*common lib auparse[^\n]*\\\r?\n[^\n]*", "SUBDIRS = common lib auparse")
            patched = patched:gsub("(SUBDIRS%s*=%s*common lib auparse)\r?\n\tm4 docs rules", "%1")
            if patched ~= text then fs.write(min, patched) end
        end
    end,
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "audit",
        "auparse",
      },
      binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
