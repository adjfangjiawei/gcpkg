-- poco-prometheus 1.14.0 -- atomic Poco Prometheus component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "poco--pocoproject/prometheus",
    version = "1.14.0",
    license = "BSL-1.0",
    homepage = "https://pocoproject.org",
    description = "Poco atomic Prometheus metrics exporter library",
    source = {
        url = "https://codeload.github.com/pocoproject/poco/tar.gz/refs/tags/poco-1.14.0-release",
        strip = 1,
    },
    dependencies = { "poco--pocoproject/net", "poco--pocoproject/util" },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        local keep = { ["libPocoPrometheus.a"] = true, ["libPocoPrometheus.so"] = true }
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
        libs = { "PocoPrometheus" },
        binaries = {},
    },
}
