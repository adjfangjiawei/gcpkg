-- usockets 0.8.8 -- miniscule cross-platform eventing, networking, and crypto C library.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

return recipe.make {
    name = "usockets--unetworking",
    version = "0.8.8",
    license = "Apache-2.0",
    homepage = "https://github.com/uNetworking/uSockets",
    description = "Miniscule cross-platform eventing, networking, and crypto library for async applications",
    source = {
        url = "https://codeload.github.com/uNetworking/uSockets/tar.gz/refs/tags/v0.8.8",
        strip = 1,
    },
    dependencies = {},
    make = {
        vars = function(ctx) return { PREFIX = ctx.prefix } end,
        targets = { "default" },
        install_target = "",
    },
    post_install = function(ctx)
        fs.mkdirs(ctx.prefix .. "/include")
        fs.mkdirs(ctx.prefix .. "/lib")
        ctx.exec({ "cp", "-a", ctx.src .. "/src/libusockets.h", ctx.prefix .. "/include/" }, { cwd = ctx.src, log = ctx.log })
        ctx.exec({ "cp", "-a", ctx.src .. "/uSockets.a", ctx.prefix .. "/lib/libusockets.a" }, { cwd = ctx.src, log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "usockets" },
    },
}
