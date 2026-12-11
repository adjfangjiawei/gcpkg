-- libnl-core 3.11.0 -- atomic libnl-suite libnl-3 component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.autotools {
    name = "libnl--thom311/core", version = "3.11.0", license = "LGPL-2.1-only",
    homepage = "https://github.com/thom311/libnl",
    description = "libnl atomic core Netlink socket library (libnl-3)",
    source = { url = "https://github.com/thom311/libnl/releases/download/libnl3_11_0/libnl-3.11.0.tar.gz", strip = 1 },
    dependencies = {  },
    autotools = { args = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "nl-genl-3", "nl-route-3", "nl-nf-3", "nl-idiag-3", "nl-xfrm-3" }) do
            local pat = "^lib" .. other:gsub("%-", "%%-") .. "[%.]"
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match(pat) then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
            fs.rm(util.join(ctx.prefix, "lib", "pkgconfig", "lib" .. other .. ".0.pc"))
        end
    end,
    exports = { includes = { "@PREFIX@/include", "@PREFIX@/include/libnl3" }, libdirs = { "@LIBDIR@" }, libs = { "nl-3" }, binaries = {} },
}
