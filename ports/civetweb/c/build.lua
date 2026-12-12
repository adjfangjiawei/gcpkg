-- civetweb-c v1.16 -- atomic CivetWeb pure-C embedded HTTP/WebSocket server library.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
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
