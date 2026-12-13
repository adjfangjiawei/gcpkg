-- Atomic `ports/libssh2`: pure C library-only CMake build linking atomic `ports/openssl/crypto` + optional `zlib`,
-- `$ORIGIN` RPATH, pure relative libssh2Config.cmake & libssh2.pc (ZERO tests/examples/bare shell!).
local util = require("gcpkg.util")

return {
    build = function(ctx)
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end

        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local isShared = (ctx.active_features and ctx.active_features.shared == true)
        local ver = tostring(ctx.version or "1.11.1")
        local sover = "1"
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"

        local cryptoDep = assert(ctx.dep("ports/openssl/crypto"), "missing ports/openssl/crypto")
        local osslCfgDep = ctx.dep("ports/openssl/config")
        local zDep = ctx.dep("ports/zlib--madler")
        local depKeys = { cryptoDep.key }
        if zDep then depKeys[#depKeys + 1] = zDep.key end
        local rpaths = table.concat(atomic.rpath_for_deps({ os = targetOs }, depKeys), ";")

        local cryptoLib = util.join(cryptoDep.prefix, "lib",
            atomic.shared_lib_names("crypto", cryptoDep.version, "3", targetOs)[cryptoDep.linkage == "shared" and "link" or "static"])
        local incList = { util.join(cryptoDep.prefix, "include") }
        if osslCfgDep then incList[#incList + 1] = util.join(osslCfgDep.prefix, "include") end

        local args = {
            "-DCRYPTO_BACKEND=OpenSSL",
            "-DOPENSSL_CRYPTO_LIBRARY=" .. cryptoLib,
            "-DOPENSSL_INCLUDE_DIR=" .. incList[1],
            "-DBUILD_EXAMPLES=OFF",
            "-DBUILD_TESTING=OFF",
            "-DCMAKE_POSITION_INDEPENDENT_CODE=ON",
            "-DCMAKE_INSTALL_RPATH=" .. rpaths,
            "-DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF",
        }
        if not zDep then
            args[#args + 1] = "-DENABLE_ZLIB_COMPRESSION=OFF"
            args[#args + 1] = "-DCMAKE_DISABLE_FIND_PACKAGE_ZLIB=ON"
        end

        local spec = recipe.define {
            kind = "cmake",
            cmake = { generator = "Ninja", args = args },
            post_install = function(c)
                local fs = c.fs
                assert(fs.isfile(util.join(c.prefix, "include", "libssh2.h")), "libssh2: missing include/libssh2.h")
                local lic = util.join(c.src, "COPYING")
                if fs.isfile(lic) then
                    fs.mkdirs(util.join(c.prefix, "share", "doc", "libssh2"))
                    fs.copy(lic, util.join(c.prefix, "share", "doc", "libssh2", "COPYING"))
                end
                local names = atomic.shared_lib_names("ssh2", ver, sover, targetOs)
                local findDeps = {
                    { package = "OpenSSLCrypto", target = "OpenSSL::Crypto", key = cryptoDep.key },
                }
                local linkLibs = { "OpenSSL::Crypto" }
                local pcReqs = { "libcrypto" }
                if zDep then
                    findDeps[#findDeps + 1] = { package = "ZLIB", target = "ZLIB::ZLIB", key = zDep.key }
                    linkLibs[#linkLibs + 1] = "ZLIB::ZLIB"
                    pcReqs[#pcReqs + 1] = "zlib"
                end
                atomic.write_cmake_config({
                    prefix = c.prefix,
                    package = "libssh2",
                    target = "libssh2::libssh2",
                    version = ver,
                    kind = isShared and "SHARED" or "STATIC",
                    location = "lib/" .. (isShared and names.real or names.static),
                    soname = isShared and names.soname or nil,
                    find_deps = findDeps,
                    link_libraries = linkLibs,
                })
                atomic.write_pc({
                    prefix = c.prefix,
                    name = "libssh2",
                    file = "libssh2",
                    description = "Library for SSH-based communication",
                    version = ver,
                    requires_private = pcReqs,
                    libs = { "-lssh2" },
                })
            end,
            exports = {
                includes = { "@PREFIX@/include" },
                libdirs = { "@LIBDIR@" },
                libs = { "ssh2" },
                binaries = {},
            },
        }
        local res = spec.build(ctx)
        res.linkage = isShared and "shared" or "static"
        return res
    end,
}
