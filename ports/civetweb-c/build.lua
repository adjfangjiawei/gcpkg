-- civetweb-c v1.16 -- atomic CivetWeb pure-C embedded HTTP/WebSocket server library.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "civetweb-c",
    version = "v1.16",
    license = "MIT",
    homepage = "https://github.com/civetweb/civetweb",
    description = "Atomic CivetWeb pure-C embedded HTTP/WebSocket server library (no C++ wrapper)",
    source = {
        url = "https://codeload.github.com/civetweb/civetweb/tar.gz/refs/tags/v1.16",
        strip = 1,
    },
    dependencies = {},
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        local libdir = util.join(ctx.prefix, "lib")
        for _, f in ipairs(fs.listdir(libdir) or {}) do
            if f:match("^libcivetweb%-cpp") then fs.rm(util.join(libdir, f)) end
        end
        fs.rm(util.join(ctx.prefix, "include", "CivetServer.h"))
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "civetweb" },
        link_flags = { "-lpthread", "-ldl" },
        binaries = {},
    },
}
