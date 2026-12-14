-- Unified Lightweight Atomic Build Engine for `ports/libssh2/*` (Redline 6 / §7.3).
-- Architecture (ZERO upstream CMakeLists.txt execution):
--   L0 `ports/libssh2/config`         : pure-platform `libssh2_config.h` + public/internal headers
--   L1 `ports/libssh2/crypto-openssl` : OpenSSL crypto backend (`openssl.c`, `crypt.c`, `mac.c`, `pem.c`, chacha/poly/blowfish/bcrypt)
--   L2 `ports/libssh2/kex`            : SSH2 key exchange (`kex.c`)
--   L2 `ports/libssh2/hostkey`        : host key verification, known_hosts, publickey (`hostkey.c`, `knownhost.c`, `publickey.c`)
--   L2 `ports/libssh2/userauth`       : SSH2 user authentication (`userauth.c`, `userauth_kbd_packet.c`)
--   L2 `ports/libssh2/transport`      : session, packet, channel, transport, comp (optional zlib), keepalive, misc, global, version
--   L2 `ports/libssh2/sftp`           : SFTP subsystem (`sftp.c`)
--   L2 `ports/libssh2/scp`            : SCP subsystem (`scp.c`)
--   L2 `ports/libssh2/agent`          : SSH agent & forwarding (`agent.c`, `agent_fwd.c`)
--   L3 `ports/libssh2/lib`            : thin-assembled `libssh2.{a,so,dylib}` (ZERO C recompilation!)
--   Root `ports/libssh2`              : zero-rebuild umbrella meta port (forwards `lib` exports for downstream compatibility)
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

-- Exact deterministic classification of every `src/*.c` file in libssh2 1.11.x.
-- Non-OpenSSL crypto backends are explicitly marked `"_excluded"` so drift detection stays strict.
local SOURCE_MAP = {
    -- crypto-openssl
    ["openssl.c"]             = "crypto-openssl",
    ["crypt.c"]               = "crypto-openssl",
    ["mac.c"]                 = "crypto-openssl",
    ["pem.c"]                 = "crypto-openssl",
    ["bcrypt_pbkdf.c"]        = "crypto-openssl",
    ["blowfish.c"]            = "crypto-openssl",
    ["chacha.c"]              = "crypto-openssl",
    ["cipher-chachapoly.c"]   = "crypto-openssl",
    ["poly1305.c"]            = "crypto-openssl",
    -- excluded alternative crypto backends
    ["libgcrypt.c"]           = "_excluded",
    ["mbedtls.c"]             = "_excluded",
    ["wincng.c"]              = "_excluded",
    ["os400qc3.c"]            = "_excluded",
    -- kex
    ["kex.c"]                 = "kex",
    -- hostkey
    ["hostkey.c"]             = "hostkey",
    ["knownhost.c"]           = "hostkey",
    ["publickey.c"]           = "hostkey",
    -- userauth
    ["userauth.c"]            = "userauth",
    ["userauth_kbd_packet.c"] = "userauth",
    -- transport
    ["session.c"]             = "transport",
    ["transport.c"]           = "transport",
    ["packet.c"]              = "transport",
    ["channel.c"]             = "transport",
    ["comp.c"]                = "transport",
    ["global.c"]              = "transport",
    ["keepalive.c"]           = "transport",
    ["misc.c"]                = "transport",
    ["version.c"]             = "transport",
    -- sftp
    ["sftp.c"]                = "sftp",
    -- scp
    ["scp.c"]                 = "scp",
    -- agent
    ["agent.c"]               = "agent",
    ["agent_fwd.c"]           = "agent",
}

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
end

local function first_inc(dep)
    if not dep then return nil end
    if type(dep.includes) == "table" and dep.includes[1] then return dep.includes[1] end
    if dep.prefix then return util.join(dep.prefix, "include") end
    return nil
end

local function collect_atom_sources(fs, srcSubDir, atomName)
    local out = {}
    local files = fs.walk_files(srcSubDir) or {}
    table.sort(files)
    for _, rel in ipairs(files) do
        local norm = rel:gsub("\\", "/")
        if not norm:find("/") and norm:match("%.c$") then
            local owner = SOURCE_MAP[norm]
            if not owner then
                error("E_RECIPE_SOURCE_DRIFT: libssh2 unclassified upstream source src/" .. norm)
            end
            if owner == atomName then
                out[#out + 1] = util.join(srcSubDir, norm)
            end
        end
    end
    assert(#out > 0, "libssh2/" .. atomName .. ": resolved 0 source files in " .. srcSubDir)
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
            local ver = tostring(ctx.version or "1.11.1")
            atomic.check_version_range(ctx.name, ver, "1.0.0", "6.99.99")

            local srcDir = recipe.acquire_source(ctx)
            local pmRaw = yaml.parse(assert(fs.read(util.join(ctx.port_dir, "..", "platform_macros.yaml")))) or {}
            local macros = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)

            local incDir = util.join(ctx.prefix, "include")
            local privDir = util.join(ctx.prefix, "share", "libssh2-internal")
            fs.mkdirs(incDir)
            fs.mkdirs(privDir)

            local cfgOut = util.join(privDir, "libssh2_config.h")
            atomic.render_config_h({ output = cfgOut, macros = macros, guard = "GCPKG_LIBSSH2_CONFIG_H" })
            if prof.os == "windows" then
                fs.write(cfgOut, (fs.read(cfgOut) or "") .. "\n#ifdef _MSC_VER\n#include <BaseTsd.h>\ntypedef SSIZE_T ssize_t;\n#define strcasecmp _stricmp\n#define strncasecmp _strnicmp\n#endif\n")
            end

            -- Copy public headers
            local srcInc = util.join(srcDir, "include")
            for _, h in ipairs({ "libssh2.h", "libssh2_publickey.h", "libssh2_sftp.h" }) do
                assert(fs.isfile(util.join(srcInc, h)), "libssh2/config: missing include/" .. h)
                fs.copy(util.join(srcInc, h), util.join(incDir, h))
            end

            -- Copy internal src/*.h headers
            local srcSub = util.join(srcDir, "src")
            for _, rel in ipairs(fs.walk_files(srcSub) or {}) do
                local norm = rel:gsub("\\", "/")
                if not norm:find("/") and norm:match("%.h$") then
                    fs.copy(util.join(srcSub, norm), util.join(privDir, norm))
                end
            end

            local lic = util.join(srcDir, "COPYING")
            if fs.isfile(lic) then
                fs.mkdirs(util.join(ctx.prefix, "share", "doc", "libssh2"))
                fs.copy(lic, util.join(ctx.prefix, "share", "doc", "libssh2", "COPYING"))
            end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "libssh2_config",
                target = "libssh2::config",
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "libssh2_config",
                file = "libssh2_config",
                description = "libssh2 L0 pure-platform config and headers",
                version = ver,
                libs = {},
            })
            return {
                includes = { incDir },
                libdirs = {},
                libs = {},
                cmake_package = "libssh2_config",
                cmake_target = "libssh2::config",
                pc_name = "libssh2_config",
            }
        end,
    }
end

function M.atom(spec)
    assert(type(spec) == "table" and spec.atom_name and spec.lib_name, "libssh2/_common: missing atom spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "1.11.1")
            atomic.check_version_range(ctx.name, ver, "1.0.0", "6.99.99")

            local cfgDep = assert(ctx.dep("ports/libssh2/config"), "missing ports/libssh2/config")
            local cryptoDep = assert(ctx.dep("ports/openssl/crypto"), "missing ports/openssl/crypto")
            local zDep = ctx.dep("ports/zlib--madler/libz") or ctx.dep("ports/zlib--madler")
            local srcDir = recipe.acquire_source(ctx)
            local sources = collect_atom_sources(fs, util.join(srcDir, "src"), spec.atom_name)

            local privInc = util.join(cfgDep.prefix, "share", "libssh2-internal")
            local pubInc = util.join(cfgDep.prefix, "include")
            fs.mkdirs(util.join(ctx.prefix, "include"))

            local incDirs = { privInc, pubInc, util.join(srcDir, "src"), util.join(srcDir, "include") }
            local cInc = first_inc(cryptoDep)
            if cInc then incDirs[#incDirs + 1] = cInc end

            local defs = { "HAVE_CONFIG_H", "LIBSSH2_OPENSSL" }
            if spec.atom_name == "transport" and zDep then
                defs[#defs + 1] = "LIBSSH2_HAVE_ZLIB"
                local zInc = first_inc(zDep)
                if zInc then incDirs[#incDirs + 1] = zInc end
            end

            local findDeps, linkTargets, pcReqs = {}, {}, {}
            for _, dm in ipairs(ctx.deps() or {}) do
                if dm.exports_link_artifacts ~= false and dm.cmake_package and dm.cmake_target and dm.key then
                    findDeps[#findDeps + 1] = { package = dm.cmake_package, target = dm.cmake_target, key = dm.key }
                    linkTargets[#linkTargets + 1] = dm.cmake_target
                    if dm.pc_name then pcReqs[#pcReqs + 1] = dm.pc_name end
                end
            end

            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = util.uniq(incDirs),
                defines = defs,
                c_standard = "11",
            })

            local libNames = atomic.shared_lib_names(spec.lib_name, ver, "1", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = spec.cmake_package,
                target = spec.cmake_target,
                version = ver,
                kind = "STATIC",
                location = "lib/" .. libNames.static,
                find_deps = findDeps,
                link_libraries = linkTargets,
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = spec.pc_name,
                file = spec.pc_name,
                description = spec.description or ("libssh2 atomic component: " .. spec.atom_name),
                version = ver,
                requires = util.uniq(pcReqs),
                libs = { "-l" .. spec.lib_name },
            })
            return {
                linkage = "static",
                includes = { pubInc },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
            }
        end,
    }
end

function M.lib()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                return ctx.use("plugins/recipe").install_channel(ctx)
            end

            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "1.11.1")
            local sover = "1"
            local isShared = (ctx.active_features and ctx.active_features.shared == true)

            local cfgDep = assert(ctx.dep("ports/libssh2/config"), "missing ports/libssh2/config")
            local cryptoDep = assert(ctx.dep("ports/openssl/crypto"), "missing ports/openssl/crypto")
            local zDep = ctx.dep("ports/zlib--madler/libz") or ctx.dep("ports/zlib--madler")

            local atomOrder = {
                { id = "ports/libssh2/sftp",           lib = "ssh2_sftp" },
                { id = "ports/libssh2/scp",            lib = "ssh2_scp" },
                { id = "ports/libssh2/agent",          lib = "ssh2_agent" },
                { id = "ports/libssh2/userauth",       lib = "ssh2_userauth" },
                { id = "ports/libssh2/hostkey",        lib = "ssh2_hostkey" },
                { id = "ports/libssh2/kex",            lib = "ssh2_kex" },
                { id = "ports/libssh2/transport",      lib = "ssh2_transport" },
                { id = "ports/libssh2/crypto-openssl", lib = "ssh2_crypto_openssl" },
            }
            local atomLibs = {}
            for _, a in ipairs(atomOrder) do
                local dm = assert(ctx.dep(a.id), "missing " .. a.id)
                atomLibs[#atomLibs + 1] = assert(atomic.find_dep_lib(dm, { a.lib }, { static_only = true }), "missing archive for " .. a.id)
            end

            local extLibs, rpathDeps, findDeps, linkTargets, pcReqs = {}, {}, {}, {}, {}
            local cryptoLib = assert(atomic.find_dep_lib(cryptoDep, { "crypto" }), "missing libcrypto")
            extLibs[#extLibs + 1] = cryptoLib
            if cryptoDep.scope ~= "system" and cryptoDep.key then
                rpathDeps[#rpathDeps + 1] = cryptoDep.key
                findDeps[#findDeps + 1] = {
                    package = cryptoDep.cmake_package or "OpenSSLCrypto",
                    target = cryptoDep.cmake_target or "OpenSSL::Crypto",
                    key = cryptoDep.key,
                }
                linkTargets[#linkTargets + 1] = cryptoDep.cmake_target or "OpenSSL::Crypto"
            else
                linkTargets[#linkTargets + 1] = "crypto"
            end
            pcReqs[#pcReqs + 1] = cryptoDep.pc_name or "libcrypto"

            if zDep then
                local zLib = assert(atomic.find_dep_lib(zDep, { "z", "zlib" }), "missing libz")
                extLibs[#extLibs + 1] = zLib
                if zDep.scope ~= "system" and zDep.key then
                    rpathDeps[#rpathDeps + 1] = zDep.key
                    findDeps[#findDeps + 1] = {
                        package = zDep.cmake_package or "ZLIB",
                        target = zDep.cmake_target or "ZLIB::ZLIB",
                        key = zDep.key,
                    }
                    linkTargets[#linkTargets + 1] = zDep.cmake_target or "ZLIB::ZLIB"
                else
                    linkTargets[#linkTargets + 1] = "z"
                end
                pcReqs[#pcReqs + 1] = zDep.pc_name or "zlib"
            end

            local sysLibs = {}
            if prof.os == "windows" then
                sysLibs[#sysLibs + 1] = "ws2_32"
                sysLibs[#sysLibs + 1] = "crypt32"
            elseif prof.posix and prof.os ~= "macos" then
                sysLibs[#sysLibs + 1] = "pthread"
                sysLibs[#sysLibs + 1] = "dl"
            end

            -- Copy public headers into lib prefix
            local dstInc = util.join(ctx.prefix, "include")
            local srcInc = util.join(cfgDep.prefix, "include")
            fs.mkdirs(dstInc)
            for _, rel in ipairs(fs.walk_files(srcInc) or {}) do
                if rel:match("%.h$") then
                    fs.copy(util.join(srcInc, rel), util.join(dstInc, rel))
                end
            end
            local docSrc = util.join(cfgDep.prefix, "share", "doc", "libssh2", "COPYING")
            if fs.isfile(docSrc) then
                fs.mkdirs(util.join(ctx.prefix, "share", "doc", "libssh2"))
                fs.copy(docSrc, util.join(ctx.prefix, "share", "doc", "libssh2", "COPYING"))
            end

            local allLinkLibs = {}
            for _, l in ipairs(extLibs) do allLinkLibs[#allLinkLibs + 1] = l end
            for _, s in ipairs(sysLibs) do allLinkLibs[#allLinkLibs + 1] = s end

            atomic.assemble_library(ctx, {
                lib_name = "ssh2",
                version = ver,
                soversion = sover,
                shared = isShared,
                atom_archives = atomLibs,
                link_libs = allLinkLibs,
                dep_keys = rpathDeps,
            })
            local names = atomic.shared_lib_names("ssh2", ver, sover, prof.os)

            local fullLinkTargets = {}
            for _, t in ipairs(linkTargets) do fullLinkTargets[#fullLinkTargets + 1] = t end
            for _, s in ipairs(sysLibs) do fullLinkTargets[#fullLinkTargets + 1] = s end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "libssh2",
                target = "libssh2::libssh2",
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and names.real or names.static),
                soname = isShared and names.soname or nil,
                find_deps = findDeps,
                link_libraries = fullLinkTargets,
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "libssh2",
                file = "libssh2",
                description = "Library for SSH2 communication (thin-assembled from 8 functional atoms)",
                version = ver,
                requires_private = util.uniq(pcReqs),
                libs = { "-lssh2" },
                libs_private = (prof.os == "windows") and { "-lws2_32", "-lcrypt32" } or {},
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { dstInc },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "ssh2" },
                binaries = {},
                cmake_package = "libssh2",
                cmake_target = "libssh2::libssh2",
                pc_name = "libssh2",
            }
        end,
    }
end

return M
