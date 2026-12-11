-- libdecor 0.2.5 -- gcpkg port definition.
-- Static Wayland decoration library on source-built wayland/wayland-protocols.
-- License files are installed under share/doc/libdecor by gcpkg.port_helpers.
local recipe = require("gcpkg.recipe")
local helpers = require("gcpkg.port_helpers")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.meson {
    name = "libdecor--freedesktop",
    version = "0.2.5",
    license = "MIT",
    homepage = "https://gitlab.freedesktop.org/libdecor/libdecor",
    description = "libdecor static Wayland decoration library on source-built Wayland ports",
    source = { url = "https://gitlab.freedesktop.org/libdecor/libdecor/-/archive/0.2.5/libdecor-0.2.5.tar.gz", sha256 = "39c109a9a7eae943ba34d18a282c447d5729f9c486c8bc05ea305e4acd341522", strip = 1 },
    dependencies = { "meson--mesonbuild", "wayland--freedesktop", "wayland-protocols--freedesktop" },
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
