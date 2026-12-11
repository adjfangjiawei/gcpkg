-- mbedtls-tls 3.6.2 -- atomic mbedtls-suite mbedtls component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "mbedtls--mbed-tls/tls", version = "3.6.2", license = "Apache-2.0",
    homepage = "https://www.trustedfirmware.org/projects/mbed-tls/",
    description = "MbedTLS atomic TLS/DTLS protocol library",
    source = { url = "https://github.com/Mbed-TLS/mbedtls/releases/download/mbedtls-3.6.2/mbedtls-3.6.2.tar.bz2", strip = 1 },
    dependencies = { "mbedtls--mbed-tls/x509", "mbedtls--mbed-tls/crypto" },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "mbedcrypto", "mbedx509" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") or f == ("lib" .. other .. ".a") or f == ("lib" .. other .. ".so") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "mbedtls" }, binaries = {} },
}
