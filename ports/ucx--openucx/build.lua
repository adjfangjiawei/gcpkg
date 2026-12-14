-- ucx 1.23.2 -- gcpkg port definition.
-- Autotools; CUDA/ROCm support is optional and comes from the 'nvidia' SDK port when enabled.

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
        args = { "CFLAGS=-Wno-error" },
    },
    pre_build = function(ctx)
        if not fs.isfile(ctx.src .. '/configure') then
            ctx.exec({ './autogen.sh' }, { cwd = ctx.src, log = ctx.log })
        end
        -- Static builds have a circular dependency libucs -> libucm -> ucs_load_modules.
        local pmk = ctx.src .. '/src/tools/profile/Makefile.in'
        local txt = fs.read(pmk)
        if txt and not txt:find('ucx_read_profile_LDFLAGS = -Wl,--start-group', 1, true) then
            txt = txt:gsub(
                'ucx_read_profile_LDADD = \\\n\t$(abs_top_builddir)/src/ucs/libucs.la',
                'ucx_read_profile_LDADD = \\\n\t$(abs_top_builddir)/src/ucs/libucs.la $(abs_top_builddir)/src/ucm/libucm.la $(abs_top_builddir)/src/ucs/libucs.la',
                1
            )
            fs.write(pmk, txt)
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
        "ucp",
        "ucs",
        "uct",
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
