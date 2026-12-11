-- linbox--linbox-team 1.7.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "linbox--linbox-team",
    version = "1.7.1",
    license = "LGPL-2.1-or-later",
    homepage = "https://github.com/linbox-team/linbox",
    description = "LinBox C++ template library for exact high-performance linear algebra",

    source = {
        url = "https://codeload.github.com/linbox-team/linbox/tar.gz/refs/tags/v1.7.1",
        strip = 1,
    },
    dependencies = { "gmp--gmplib", "givaro--linbox-team", "fflas-ffpack--linbox-team", "ntl--libntl", "flint--flintlib" },
    pre_configure = function(ctx)
        local fs = require("gcpkg.fs")
        if not fs.isfile(ctx.src .. "/configure") then
            if fs.isfile(ctx.src .. "/autogen.sh") then
                ctx.exec({ "sh", "autogen.sh" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
            else
                ctx.exec({ "autoreconf", "-fi" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
            end
        end
    end,
    autotools = {
        configure_args = { "--disable-dependency-tracking", "--without-archnative" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "linbox" },
        link_flags = { "-lm" },
    },
}
