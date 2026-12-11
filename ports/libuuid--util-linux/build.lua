-- libuuid 2.40.2 -- atomic util-linux libuuid RFC 4122 UUID library (Meson build, ~5s vs 149s autotools).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.meson {
    name = "libuuid--util-linux",
    version = "2.40.2",
    license = "BSD-3-Clause",
    homepage = "https://github.com/util-linux/util-linux",
    description = "util-linux atomic libuuid RFC 4122 UUID library ONLY",
    source = { url = "https://www.kernel.org/pub/linux/utils/util-linux/v2.40/util-linux-2.40.2.tar.xz", strip = 1 },
    dependencies = {},
    meson = { options = {}, args = {} },
    post_install = function(ctx)
        for _, dir in ipairs({ "bin", "sbin" }) do
            local d = util.join(ctx.prefix, dir)
            if fs.isdir(d) then fs.rm(d) end
        end
        for _, other in ipairs({ "blkid", "mount", "smartcols", "fdisk" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
            fs.rm(util.join(ctx.prefix, "lib", "pkgconfig", other .. ".pc"))
        end
    end,
    exports = { includes = { "@PREFIX@/include", "@PREFIX@/include/uuid" }, libdirs = { "@LIBDIR@" }, libs = { "uuid" }, binaries = {} },
}
