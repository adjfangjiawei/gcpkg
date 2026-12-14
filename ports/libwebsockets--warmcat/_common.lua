-- Unified Ultra-Fine Atomic Build Engine for `ports/libwebsockets--warmcat/*` (v4.3.5, Redline 6 / §7.0 / §7.3).
-- Architecture (ZERO upstream 1,800-line CMake configure, ZERO bundled win32port/zlib!):
--   L0 `ports/libwebsockets--warmcat/config`       : declarative `lws_config.h` + `lws_config_private.h` + headers
--   L1 `ports/libwebsockets--warmcat/core`         : alloc, buflist, context, dll2, map, logs, vfs, system, misc
--   L1 `ports/libwebsockets--warmcat/plat`         : OS platform layer (Unix/Windows) + built-in poll event-loop
--   L1 `ports/libwebsockets--warmcat/core-net`     : network state machine, vhost, wsi, client connect, raw/pipe/listen
--   L1 `ports/libwebsockets--warmcat/http`         : HTTP/1.1 + HTTP/2 (HPACK) client/server roles
--   L1 `ports/libwebsockets--warmcat/ws`           : WebSocket role + permessage-deflate linking `ports/zlib--madler/libz`
--   L1 `ports/libwebsockets--warmcat/tls-openssl`  : OpenSSL TLS backend linking `ports/openssl/ssl` + `ports/openssl/crypto`
--   L2 `ports/libwebsockets--warmcat/libwebsockets`: zero-recompilation thin assembly -> `libwebsockets.a/.so` + `.pc` + CMake
--   Root `ports/libwebsockets--warmcat`            : umbrella forwarding + `pkgconfig`/`apt`/`dnf`/`brew`/`pacman` modes
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
end

local function lws_cflags(prof)
    if prof.compiler == "msvc" then
        return { "/std:c11" }
    end
    local flags = { "-std=gnu11", "-fPIC", "-Wno-deprecated-declarations", "-Wno-unused-parameter" }
    if prof.os == "linux" then
        flags[#flags + 1] = "-D_GNU_SOURCE"
    end
    if prof.os ~= "windows" then
        flags[#flags + 1] = "-pthread"
    end
    return flags
end

local function lws_internal_includes(privDir, srcLibDir, prof)
    local out = {
        privDir,
        srcLibDir,
        util.join(srcLibDir, "core"),
        util.join(srcLibDir, "core-net"),
        util.join(srcLibDir, "misc"),
        util.join(srcLibDir, "system"),
        util.join(srcLibDir, "event-libs", "poll"),
        util.join(srcLibDir, "roles"),
        util.join(srcLibDir, "roles", "http"),
        util.join(srcLibDir, "roles", "http", "compression"),
        util.join(srcLibDir, "roles", "h1"),
        util.join(srcLibDir, "roles", "h2"),
        util.join(srcLibDir, "roles", "ws"),
        util.join(srcLibDir, "roles", "ws", "ext"),
        util.join(srcLibDir, "roles", "raw-skt"),
        util.join(srcLibDir, "roles", "raw-file"),
        util.join(srcLibDir, "roles", "pipe"),
        util.join(srcLibDir, "roles", "listen"),
        util.join(srcLibDir, "tls"),
        util.join(srcLibDir, "tls", "openssl"),
    }
    if prof.os == "windows" then
        out[#out + 1] = util.join(srcLibDir, "plat", "windows")
        out[#out + 1] = util.join(srcLibDir, "..", "win32port", "win32helpers")
    else
        out[#out + 1] = util.join(srcLibDir, "plat", "unix")
    end
    return out
end

function M.config()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "4.3.5")
            local maj, min, pat = ver:match("^(%d+)%.(%d+)%.(%d+)")
            maj, min, pat = tonumber(maj) or 4, tonumber(min) or 3, tonumber(pat) or 5
            atomic.check_version_range(ctx.name, ver, "4.0.0", "10.99.99")

            local withTls = (type(ctx.has_feature) ~= "function") or ctx.has_feature("tls")
            local withH2 = (type(ctx.has_feature) ~= "function") or ctx.has_feature("http2")

            local srcDir = recipe.acquire_source(ctx)
            local pmRaw = yaml.parse(assert(fs.read(util.join(ctx.port_dir, "..", "platform_macros.yaml")))) or {}
            local pubMacros = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)
            local privMacros = atomic.resolve_platform_macros(pmRaw.private_macros or {}, prof)

            pubMacros.LWS_LIBRARY_VERSION = '"' .. ver .. '"'
            pubMacros.LWS_LIBRARY_VERSION_MAJOR = maj
            pubMacros.LWS_LIBRARY_VERSION_MINOR = min
            pubMacros.LWS_LIBRARY_VERSION_PATCH = pat
            pubMacros.LWS_LIBRARY_VERSION_PATCH_ELABORATED = '"' .. tostring(pat) .. '"'
            pubMacros.LWS_LIBRARY_VERSION_NUMBER = maj * 1000000 + min * 1000 + pat
            pubMacros.LWS_BUILD_HASH = '"gcpkg-' .. ver .. '"'

            if withH2 then
                pubMacros.LWS_ROLE_H2 = 1
                pubMacros.LWS_WITH_HTTP2 = 1
            end
            if withTls then
                pubMacros.LWS_WITH_TLS = 1
                pubMacros.LWS_WITH_TLS_SESSIONS = 1
                pubMacros.LWS_OPENSSL_SUPPORT = 1
                pubMacros.LWS_SSL_CLIENT_USE_OS_CA_CERTS = 1
                pubMacros.LWS_OPENSSL_CLIENT_CERTS = (prof.os == "windows") and '"."' or '"/etc/ssl/certs"'
                pubMacros.LWS_HAVE_OPENSSL_ECDH_H = 1
                pubMacros.LWS_HAVE_OPENSSL_STACK = 1
                pubMacros.LWS_HAVE_EVP_MD_CTX_free = 1
                pubMacros.LWS_HAVE_HMAC_CTX_new = 1
                pubMacros.LWS_HAVE_RSA_SET0_KEY = 1
                pubMacros.LWS_HAVE_BN_bn2binpad = 1
                pubMacros.LWS_HAVE_ECDSA_SIG_set0 = 1
                pubMacros.LWS_HAVE_EC_POINT_get_affine_coordinates = 1
                pubMacros.LWS_HAVE_EC_KEY_new_by_curve_name = 1
                pubMacros.LWS_HAVE_SSL_CTX_get0_certificate = 1
                pubMacros.LWS_HAVE_SSL_CTX_load_verify_file = 1
                pubMacros.LWS_HAVE_SSL_CTX_load_verify_dir = 1
                pubMacros.LWS_HAVE_SSL_CTX_set1_param = 1
                pubMacros.LWS_HAVE_SSL_CTX_set_ciphersuites = 1
                pubMacros.LWS_HAVE_SSL_EXTRA_CHAIN_CERTS = 1
                pubMacros.LWS_HAVE_SSL_get0_alpn_selected = 1
                pubMacros.LWS_HAVE_SSL_set_alpn_protos = 1
                pubMacros.LWS_HAVE_SSL_SET_INFO_CALLBACK = 1
                pubMacros.LWS_HAVE_SSL_SESSION_set_time = 1
                pubMacros.LWS_HAVE_SSL_SESSION_up_ref = 1
                pubMacros.LWS_HAVE_TLS_CLIENT_METHOD = 1
                pubMacros.LWS_HAVE_TLSV1_2_CLIENT_METHOD = 1
                pubMacros.LWS_HAVE_X509_get_key_usage = 1
                pubMacros.LWS_HAVE_X509_VERIFY_PARAM_set1_host = 1
            end

            local pubInc = util.join(ctx.prefix, "include")
            local privDir = util.join(ctx.prefix, "share", "lws-internal")
            fs.mkdirs(pubInc)
            fs.mkdirs(privDir)

            -- Copy all public include/** headers
            local srcInc = util.join(srcDir, "include")
            for _, rel in ipairs(fs.walk_files(srcInc) or {}) do
                local norm = rel:gsub("\\", "/")
                if norm:match("%.h$") then
                    local dst = util.join(pubInc, norm)
                    fs.mkdirs(util.dirname(dst))
                    fs.copy(util.join(srcInc, norm), dst)
                end
            end

            atomic.render_config_h({
                output = util.join(pubInc, "lws_config.h"),
                macros = pubMacros,
                guard = "GCPKG_LWS_CONFIG_H",
            })
            atomic.render_config_h({
                output = util.join(privDir, "lws_config_private.h"),
                macros = privMacros,
                guard = "GCPKG_LWS_CONFIG_PRIVATE_H",
            })

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "libwebsockets_config",
                target = "libwebsockets::config",
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            return {
                includes = { pubInc, privDir },
                libdirs = {},
                libs = {},
                cmake_package = "libwebsockets_config",
                cmake_target = "libwebsockets::config",
            }
        end,
    }
end

function M.atom(spec)
    assert(type(spec) == "table" and spec.atom_name and spec.lib_name, "lws/_common: missing atom spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "4.3.5")
            atomic.check_version_range(ctx.name, ver, "4.0.0", "10.99.99")

            local cfgDep = assert(ctx.dep("ports/libwebsockets--warmcat/config"),
                "lws/" .. spec.atom_name .. ": missing ports/libwebsockets--warmcat/config")
            local srcDir = recipe.acquire_source(ctx)
            local srcLibDir = util.join(srcDir, "lib")
            local pubInc = util.join(cfgDep.prefix, "include")
            local privDir = util.join(cfgDep.prefix, "share", "lws-internal")

            local relList = (type(spec.sources) == "function") and spec.sources(ctx, prof) or spec.sources
            local sources = {}
            for _, rel in ipairs(relList or {}) do
                local p = util.join(srcDir, rel)
                assert(fs.isfile(p), "lws/" .. spec.atom_name .. ": missing " .. rel)
                sources[#sources + 1] = p
            end

            local incDirs = { pubInc, privDir }
            for _, d in ipairs(lws_internal_includes(privDir, srcLibDir, prof)) do
                incDirs[#incDirs + 1] = d
            end
            for _, depName in ipairs(spec.extra_inc_deps or {}) do
                local d = ctx.dep(depName)
                if d then
                    for _, inc in ipairs(d.includes or {}) do incDirs[#incDirs + 1] = inc end
                end
            end

            local defs = { "LWS_BUILDING_STATIC" }
            if prof.os == "windows" then
                defs[#defs + 1] = "_CRT_SECURE_NO_WARNINGS"
                defs[#defs + 1] = "WIN32_LEAN_AND_MEAN"
            end

            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = incDirs,
                defines = defs,
                cflags = lws_cflags(prof),
            })
            return {
                linkage = "static",
                includes = { pubInc },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { spec.lib_name },
            }
        end,
    }
end

function M.libwebsockets()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "4.3.5")
            local isShared = (type(ctx.has_feature) == "function" and ctx.has_feature("shared"))
            local withTls = (type(ctx.has_feature) ~= "function") or ctx.has_feature("tls")

            local cfgDep = assert(ctx.dep("ports/libwebsockets--warmcat/config"), "missing lws/config")
            local coreDep = assert(ctx.dep("ports/libwebsockets--warmcat/core"), "missing lws/core")
            local platDep = assert(ctx.dep("ports/libwebsockets--warmcat/plat"), "missing lws/plat")
            local netDep = assert(ctx.dep("ports/libwebsockets--warmcat/core-net"), "missing lws/core-net")
            local httpDep = assert(ctx.dep("ports/libwebsockets--warmcat/http"), "missing lws/http")
            local wsDep = assert(ctx.dep("ports/libwebsockets--warmcat/ws"), "missing lws/ws")
            local zlibDep = assert(ctx.dep("ports/zlib--madler/libz"), "missing ports/zlib--madler/libz")

            local archives = {
                assert(atomic.find_dep_lib(coreDep, { "lws_core" }, { static_only = true })),
                assert(atomic.find_dep_lib(platDep, { "lws_plat" }, { static_only = true })),
                assert(atomic.find_dep_lib(netDep,  { "lws_net"  }, { static_only = true })),
                assert(atomic.find_dep_lib(httpDep, { "lws_http" }, { static_only = true })),
                assert(atomic.find_dep_lib(wsDep,   { "lws_ws"   }, { static_only = true })),
            }
            local linkLibs = { assert(atomic.find_dep_lib(zlibDep, { "z" })) }
            local depKeys = {}
            if zlibDep.key then depKeys[#depKeys + 1] = zlibDep.key end
            local reqPriv = { "zlib" }

            if withTls then
                local tlsDep = assert(ctx.dep("ports/libwebsockets--warmcat/tls-openssl"), "missing lws/tls-openssl")
                local sslDep = assert(ctx.dep("ports/openssl/ssl"), "missing ports/openssl/ssl")
                local cryptoDep = assert(ctx.dep("ports/openssl/crypto"), "missing ports/openssl/crypto")
                archives[#archives + 1] = assert(atomic.find_dep_lib(tlsDep, { "lws_tls" }, { static_only = true }))
                linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(sslDep, { "ssl" }))
                linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(cryptoDep, { "crypto" }))
                if sslDep.key then depKeys[#depKeys + 1] = sslDep.key end
                if cryptoDep.key then depKeys[#depKeys + 1] = cryptoDep.key end
                reqPriv[#reqPriv + 1] = "openssl"
            end

            local pcPriv = {}
            if prof.os == "windows" then
                linkLibs[#linkLibs + 1] = "ws2_32"
                linkLibs[#linkLibs + 1] = "crypt32"
                pcPriv = { "-lws2_32", "-lcrypt32" }
            elseif prof.os == "linux" then
                linkLibs[#linkLibs + 1] = "m"
                linkLibs[#linkLibs + 1] = "dl"
                linkLibs[#linkLibs + 1] = "pthread"
                pcPriv = { "-lm", "-ldl", "-lpthread" }
            else
                linkLibs[#linkLibs + 1] = "m"
                linkLibs[#linkLibs + 1] = "pthread"
                pcPriv = { "-lm", "-lpthread" }
            end

            -- Copy public headers from config into assembled library prefix
            local srcInc = util.join(cfgDep.prefix, "include")
            local dstInc = util.join(ctx.prefix, "include")
            fs.copy_tree(srcInc, dstInc)

            atomic.assemble_library(ctx, {
                lib_name = "websockets",
                version = ver,
                soversion = "19",
                shared = isShared,
                atom_archives = archives,
                link_libs = linkLibs,
                dep_keys = depKeys,
            })

            local names = atomic.shared_lib_names("websockets", ver, "19", prof.os)
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "libwebsockets",
                file = "libwebsockets",
                description = "Lightweight C WebSockets and HTTP/1.1+HTTP/2 client/server library",
                version = ver,
                requires_private = reqPriv,
                libs = { "-lwebsockets" },
                libs_private = pcPriv,
                cflags = { "-I${includedir}" },
            })
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "libwebsockets",
                target = "libwebsockets::websockets",
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and names.link or names.static),
                artifact_key = ctx.key,
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { dstInc },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "websockets" },
                pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
                cmake_package = "libwebsockets",
                cmake_target = "libwebsockets::websockets",
            }
        end,
    }
end

return M
