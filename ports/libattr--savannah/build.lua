-- libattr 2.5.2 -- gcpkg port definition.
-- Extended attributes (xattr) userspace library.

local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.autotools {
    name = "libattr--savannah",
    version = "2.5.2",
    license = "LGPL-2.1/GPL-2.0",
    homepage = "https://savannah.nongnu.org/projects/attr",
    description = "Extended attribute userspace library",
    source = {
        url = "https://download.savannah.nongnu.org/releases/attr/attr-2.5.2.tar.gz",
        sha256 = "39bf67452fa41d0948c2197601053f48b3d78a029389734332a6309a680c6c87",
        strip = 1,
    },
    dependencies = {},
    autotools = {
        args = {},
    },
    pre_build = function(ctx)
        if not fs.isfile(ctx.src .. '/configure') then
            ctx.exec({ 'autoreconf', '-fi' }, { cwd = ctx.src, log = ctx.log })
        end
    end,
    post_install = function(ctx)
        -- CLI utilities (attr, getfattr, setfattr) are provided by the atomic attr-cli port.
        local bindir = util.join(ctx.prefix, "bin")
        if fs.isdir(bindir) then fs.rm(bindir) end
    end,
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "attr",
      },
      binaries = {},
    },
}
