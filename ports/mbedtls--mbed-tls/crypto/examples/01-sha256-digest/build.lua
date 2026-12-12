-- Direct gcpkg build (cc.executable) for mbedtls-crypto-demo
-- Also supports in this same directory:
--   gcpkg build --system cmake
--   gcpkg build --system meson
--   gcpkg build --system gn
--   gcpkg build --system makefile
--   gcpkg build --cmd "sh build.sh"
local cc = require("gcpkg.build.cc")

return {
    name = "mbedtls-crypto-demo",
    dependencies = { "mbedtls--mbed-tls/crypto" },
    build = function(ctx)
        local bin = cc.executable {
            cxx = false,
            sources = { "src/main.c" },
            output = ctx.build_dir .. "/mbedtls_crypto_demo",
            outdir = ctx.build_dir .. "/obj",
            includes = ctx.includes,
            libdirs = ctx.libdirs,
            libs = ctx.libs,
            link_flags = ctx.link_flags,
            defines = ctx.defines,
            flags = { "-std=c99", "-O2" },
            cwd = ctx.project_dir,
            compiler = ctx.compiler and ctx.compiler.cc or nil,
            record = ctx.record,
            exec = ctx.exec,
            log = ctx.log,
            tag = "mbedtls-crypto-demo",
        }
        gcpkg.log.step("built " .. bin)
        return {}
    end,
}
