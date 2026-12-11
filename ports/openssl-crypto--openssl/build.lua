-- openssl-crypto 3.4.1 -- atomic OpenSSL libcrypto component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.make {
    name = "openssl-crypto--openssl", version = "3.4.1", license = "Apache-2.0",
    homepage = "https://www.openssl.org",
    description = "OpenSSL atomic libcrypto cryptography library ONLY (no libssl TLS stack)",
    source = { url = "https://github.com/openssl/openssl/releases/download/openssl-3.4.1/openssl-3.4.1.tar.gz", strip = 1 },
    dependencies = { "zlib--madler" },
    pre_build = function(ctx)
        local cmd = { "perl", "Configure", ctx.os:lower() .. "-" .. ctx.arch }
        local args = {
            "--prefix=" .. ctx.prefix,
            "--openssldir=" .. util.join(ctx.prefix, "ssl"),
            "--libdir=lib",
            "CC=" .. ctx.env.CC,
            "CXX=" .. ctx.env.CXX,
        }
        cmd = util.concat(cmd, ctx.all_args(args))
        ctx.exec(cmd, { cwd = ctx.src, log = ctx.log, env = ctx.env })
    end,
    make = { pass_args = false, targets = { "build_libs" }, install_target = "install_dev" },
    post_install = function(ctx)
        for _, other in ipairs({ "ssl" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
            fs.rm(util.join(ctx.prefix, "lib", "pkgconfig", "lib" .. other .. ".pc"))
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "crypto" }, link_flags = { "-lpthread", "-ldl" }, binaries = {} },
}
