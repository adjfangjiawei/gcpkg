-- ucx 1.23.2 -- gcpkg port definition.
-- Autotools; CUDA/ROCm support is optional and comes from the 'nvidia' SDK port when enabled.


local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

return recipe.autotools {
    name = "ucx--openucx",
    version = "1.23.0",
    description = "Unified Communication X (UCX)",
    license = "BSD-3-Clause",
    homepage = "https://openucx.org",
    source = {
        url = "https://codeload.github.com/openucx/ucx/tar.gz/refs/tags/v1.23.0",
        strip = 1,
    },
    dependencies = {},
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
