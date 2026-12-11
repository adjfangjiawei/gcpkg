-- poco-redis 1.14.0 -- atomic Poco Redis component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "poco--pocoproject/redis",
    version = "1.14.0",
    license = "BSL-1.0",
    homepage = "https://pocoproject.org",
    description = "Poco atomic Redis client library",
    source = {
        url = "https://codeload.github.com/pocoproject/poco/tar.gz/refs/tags/poco-1.14.0-release",
        strip = 1,
    },
    dependencies = { "poco--pocoproject/net" },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        local keep = { ["libPocoRedis.a"] = true, ["libPocoRedis.so"] = true }
        local libdir = util.join(ctx.prefix, "lib")
        for _, f in ipairs(fs.listdir(libdir) or {}) do
            if (f:match("^libPoco.*%.a$") or f:match("^libPoco.*%.so")) and not keep[f] then
                fs.rm(util.join(libdir, f))
            end
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "PocoRedis" },
        binaries = {},
    },
}
