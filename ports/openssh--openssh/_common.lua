-- Unified Ultra-Fine Atomic Build Engine for `ports/openssh--openssh/*` (v9.9p2, Redline 6 / §7.0 / §7.3).
-- Architecture (ZERO Autotools `./configure`, ZERO `make`, links owning `ports/openssl/crypto` + `ports/zlib--madler/libz`!):
--   L0 `ports/openssh--openssh/config`         : declarative `config.h` + internal headers & `openbsd-compat/*.h`
--   L1 `ports/openssh--openssh/openbsd-compat` : portable BSD/POSIX shims (`libopenbsd-compat.a`)
--   L1 `ports/openssh--openssh/sshbuf`         : sshbuf/ssherr/bitmap/krl/misc/log/addr/ttymodes primitives
--   L1 `ports/openssh--openssh/crypto-kex`     : SSH ciphers, MACs, keys, Ed25519/Curve25519, PQ KEX, XMSS, OpenSSL glue
--   L1 `ports/openssh--openssh/protocol`       : SSH packet/dispatch/channels/authfile/agent/hostfile/dns/pkcs11
--   L2 `ports/openssh--openssh/libssh`         : zero-recompilation thin assembly of `sshbuf`+`crypto-kex`+`protocol` -> `libssh.a`
--   L3 `ports/openssh--openssh/ssh`            : `ssh` client executable
--   L3 `ports/openssh--openssh/scp`            : `scp` file-copy executable
--   L3 `ports/openssh--openssh/sftp`           : `sftp` interactive file transfer executable
--   L3 `ports/openssh--openssh/ssh-keygen`     : `ssh-keygen` key management executable
--   L3 `ports/openssh--openssh/ssh-agent`      : `ssh-agent` & `ssh-add` key-agent executables
--   Root `ports/openssh--openssh`              : thin umbrella + `external`/`apt`/`dnf`/`brew`/`pacman` modes
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
end

local function openssh_cflags(prof)
    local flags = { "-std=gnu11", "-fPIC", "-Wno-deprecated-declarations", "-Wno-unused-parameter" }
    if prof.os == "linux" then
        flags[#flags + 1] = "-D_GNU_SOURCE"
    end
    return flags
end

local function openssh_sys_libs(prof)
    if prof.os == "linux" then
        return { "util", "dl", "pthread" }
    elseif prof.os == "freebsd" then
        return { "util", "pthread" }
    elseif prof.os == "macos" or prof.os == "darwin" then
        return { "resolv", "pthread" }
    end
    return { "pthread" }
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
            local ver = tostring(ctx.version or "9.9p2")

            local srcDir = recipe.acquire_source(ctx)
            local pmRaw = yaml.parse(assert(fs.read(util.join(ctx.port_dir, "..", "platform_macros.yaml")))) or {}
            local macros = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)

            local privDir = util.join(ctx.prefix, "share", "openssh-internal")
            local compatDir = util.join(privDir, "openbsd-compat")
            fs.mkdirs(compatDir)

            local cfgPath = util.join(privDir, "config.h")
            atomic.render_config_h({
                output = cfgPath,
                macros = macros,
                guard = "GCPKG_OPENSSH_CONFIG_H",
            })
            local pathsBlock = table.concat({
                "",
                '#ifndef SSHDIR',
                '#define SSHDIR "/etc/ssh"',
                '#endif',
                '#ifndef _PATH_SSH_PROGRAM',
                '#define _PATH_SSH_PROGRAM "ssh"',
                '#endif',
                '#ifndef _PATH_SSH_ASKPASS_DEFAULT',
                '#define _PATH_SSH_ASKPASS_DEFAULT "/usr/libexec/ssh-askpass"',
                '#endif',
                '#ifndef _PATH_SFTP_SERVER',
                '#define _PATH_SFTP_SERVER "/usr/libexec/sftp-server"',
                '#endif',
                '#ifndef _PATH_SSH_KEY_SIGN',
                '#define _PATH_SSH_KEY_SIGN "/usr/libexec/ssh-keysign"',
                '#endif',
                '#ifndef _PATH_SSHD_SESSION',
                '#define _PATH_SSHD_SESSION "/usr/libexec/sshd-session"',
                '#endif',
                '#ifndef _PATH_SSH_PKCS11_HELPER',
                '#define _PATH_SSH_PKCS11_HELPER "/usr/libexec/ssh-pkcs11-helper"',
                '#endif',
                '#ifndef _PATH_SSH_SK_HELPER',
                '#define _PATH_SSH_SK_HELPER "/usr/libexec/ssh-sk-helper"',
                '#endif',
                '#ifndef _PATH_SSH_PIDDIR',
                '#define _PATH_SSH_PIDDIR "/var/run"',
                '#endif',
                '#ifndef _PATH_PRIVSEP_CHROOT_DIR',
                '#define _PATH_PRIVSEP_CHROOT_DIR "/var/empty"',
                '#endif',
            }, "\n") .. "\n"
            fs.write(cfgPath, (fs.read(cfgPath) or "") .. pathsBlock)

            -- Copy root *.h and openbsd-compat/*.h into internal include tree
            for _, fn in ipairs(fs.listdir(srcDir) or {}) do
                if fn:match("%.h$") then
                    fs.copy(util.join(srcDir, fn), util.join(privDir, fn))
                end
            end
            for _, rel in ipairs(fs.walk_files(util.join(srcDir, "openbsd-compat")) or {}) do
                local norm = rel:gsub("\\", "/")
                if norm:match("%.h$") then
                    local dst = util.join(compatDir, norm)
                    fs.mkdirs(util.dirname(dst))
                    fs.copy(util.join(srcDir, "openbsd-compat", norm), dst)
                end
            end

            return {
                includes = { privDir, compatDir },
                libdirs = {},
                libs = {},
            }
        end,
    }
end

function M.atom(spec)
    assert(type(spec) == "table" and spec.atom_name and spec.lib_name, "openssh/_common: missing atom spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "9.9p2")

            local cfgDep = assert(ctx.dep("ports/openssh--openssh/config"), "missing ports/openssh--openssh/config")
            local cryptoDep = ctx.dep("ports/openssl/crypto")
            local zlibDep = ctx.dep("ports/zlib--madler/libz")
            local srcDir = recipe.acquire_source(ctx)
            local baseDir = spec.subdir and util.join(srcDir, spec.subdir) or srcDir

            local sources = {}
            for _, rel in ipairs(spec.sources or {}) do
                local p = util.join(baseDir, rel)
                assert(fs.isfile(p), "openssh/" .. spec.atom_name .. ": missing " .. rel)
                sources[#sources + 1] = p
            end

            local privDir = util.join(cfgDep.prefix, "share", "openssh-internal")
            local incDirs = { privDir, util.join(privDir, "openbsd-compat"), srcDir, util.join(srcDir, "openbsd-compat") }
            if cryptoDep then
                for _, d in ipairs(cryptoDep.includes or {}) do incDirs[#incDirs + 1] = d end
            end
            if zlibDep then
                for _, d in ipairs(zlibDep.includes or {}) do incDirs[#incDirs + 1] = d end
            end

            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = incDirs,
                cflags = openssh_cflags(prof),
            })
            return {
                linkage = "static",
                includes = { privDir },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { spec.lib_name },
            }
        end,
    }
end

function M.libssh()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local ver = tostring(ctx.version or "9.9p2")

            local bufDep = assert(ctx.dep("ports/openssh--openssh/sshbuf"), "missing sshbuf atom")
            local kexDep = assert(ctx.dep("ports/openssh--openssh/crypto-kex"), "missing crypto-kex atom")
            local protoDep = assert(ctx.dep("ports/openssh--openssh/protocol"), "missing protocol atom")

            local archives = {
                assert(atomic.find_dep_lib(bufDep,   { "ssh_buf" },   { static_only = true }), "missing ssh_buf"),
                assert(atomic.find_dep_lib(kexDep,   { "ssh_kex" },   { static_only = true }), "missing ssh_kex"),
                assert(atomic.find_dep_lib(protoDep, { "ssh_proto" }, { static_only = true }), "missing ssh_proto"),
            }
            ctx.fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.assemble_library(ctx, {
                lib_name = "ssh",
                version = ver,
                shared = false,
                atom_archives = archives,
            })
            return {
                linkage = "static",
                includes = bufDep.includes or {},
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "ssh" },
            }
        end,
    }
end

function M.tool(spec)
    assert(type(spec) == "table" and type(spec.executables) == "table", "openssh/_common: missing tool spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "9.9p2")

            local cfgDep = assert(ctx.dep("ports/openssh--openssh/config"), "missing openssh/config")
            local sshDep = assert(ctx.dep("ports/openssh--openssh/libssh"), "missing openssh/libssh")
            local compatDep = assert(ctx.dep("ports/openssh--openssh/openbsd-compat"), "missing openssh/openbsd-compat")
            local cryptoDep = assert(ctx.dep("ports/openssl/crypto"), "missing ports/openssl/crypto")
            local zlibDep = assert(ctx.dep("ports/zlib--madler/libz"), "missing ports/zlib--madler/libz")

            local libsshPath = assert(atomic.find_dep_lib(sshDep, { "ssh" }, { static_only = true }))
            local compatPath = assert(atomic.find_dep_lib(compatDep, { "openbsd-compat" }, { static_only = true }))
            local cryptoPath = assert(atomic.find_dep_lib(cryptoDep, { "crypto" }))
            local zlibPath = assert(atomic.find_dep_lib(zlibDep, { "z" }))

            local srcDir = recipe.acquire_source(ctx)
            local privDir = util.join(cfgDep.prefix, "share", "openssh-internal")
            local incDirs = { privDir, util.join(privDir, "openbsd-compat"), srcDir, util.join(srcDir, "openbsd-compat") }
            for _, d in ipairs(cryptoDep.includes or {}) do incDirs[#incDirs + 1] = d end
            for _, d in ipairs(zlibDep.includes or {}) do incDirs[#incDirs + 1] = d end

            local linkLibs = { libsshPath, compatPath, cryptoPath, zlibPath }
            for _, sl in ipairs(openssh_sys_libs(prof)) do linkLibs[#linkLibs + 1] = sl end
            local depKeys = {}
            if cryptoDep.key then depKeys[#depKeys + 1] = cryptoDep.key end
            if zlibDep.key then depKeys[#depKeys + 1] = zlibDep.key end

            local binDir = util.join(ctx.prefix, "bin")
            local binMap = {}
            for _, exe in ipairs(spec.executables) do
                local sources = {}
                for _, rel in ipairs(exe.sources) do
                    local p = util.join(srcDir, rel)
                    assert(fs.isfile(p), "openssh/" .. exe.name .. ": missing " .. rel)
                    sources[#sources + 1] = p
                end
                atomic.build_atomic_exe(ctx, {
                    exe_name = exe.name,
                    version = ver,
                    languages = "C",
                    sources = sources,
                    include_dirs = incDirs,
                    cflags = openssh_cflags(prof),
                    link_libs = linkLibs,
                    dep_keys = depKeys,
                })
                binMap[exe.name] = util.join(binDir, exe.name)
            end
            return {
                binaries = { binDir },
                bin_map = binMap,
                exports_link_artifacts = false,
            }
        end,
    }
end

return M
