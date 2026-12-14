-- libdecor 0.2.5 -- gcpkg port definition.
-- Static Wayland decoration library on source-built wayland/wayland-protocols.
-- License files are installed under share/doc/libdecor by gcpkg.port_helpers.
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
        local helpers = ctx.use("plugins/recipe").helpers
        local fs = ctx.fs
        local _spec = (function()
return recipe.meson {
    pre_build = function(ctx)
        helpers.restrict_pkgconfig(ctx)
        local plugins = util.join(ctx.src, "src", "plugins", "meson.build")
        local dummy = util.join(ctx.src, "src", "plugins", "dummy", "meson.build")
        assert(fs.isfile(plugins) and fs.isfile(dummy), "libdecor Meson plugin files are missing")
        fs.write(plugins, [=[
gtk_dep = dependency('gtk+-3.0', required: get_option('gtk'))
plugin_include_path = include_directories('.')
cairo_dep = dependency('cairo', required: false, method: 'pkg-config')
pangocairo_dep = dependency('pangocairo', required: false, method: 'pkg-config')
if cairo_dep.found() and pangocairo_dep.found()
  subdir('common')
  subdir('cairo')
endif
subdir('dummy')
if gtk_dep.found()
  subdir('gtk')
endif
]=])
        fs.write(dummy, [=[
shared_module('decor-dummy',
  sources: ['libdecor-dummy.c'],
  include_directories: [top_includepath, libdecor_includepath],
  gnu_symbol_visibility: 'hidden',
  dependencies: [libdecor_dep],
  install: true,
  install_dir: join_paths(plugindir),
)
]=])
    end,
    meson = {
        options = {},
        auto_features = "disabled",
        buildtype = "release",
        wrap_mode = "nodownload",
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "decor-0" },
        binaries = {},
        link_flags = { "-lwayland-client" },
    },
    post_install = function(ctx) helpers.license(ctx, { "LICENSE" }) end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
