-- Pure zero-rebuild umbrella composition for `ports/curl` (forwards libcurl + cli exports).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode == "external" then
            return ctx.use("plugins/channels/external").bind_external(ctx, ctx.mode_def.probe or {})
        end
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            local fn = ch.install or ch.install_pkg
            return fn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end
        local res = ctx.use("plugins/recipe").meta({}).build(ctx)
        local lib = ctx.dep("ports/curl/libcurl")
        if lib then
            res.includes = lib.includes
            res.libdirs = lib.libdirs
            res.libs = lib.libs
            res.defines = lib.defines
            res.linkage = lib.linkage
            res.cmake_package = lib.cmake_package
            res.cmake_target = lib.cmake_target
            res.pc_name = lib.pc_name
            if lib.prefix then
                res.pkgconfig_dirs = { util.join(lib.prefix, "lib", "pkgconfig") }
            end
        end
        local cli = ctx.dep("ports/curl/cli")
        if cli and cli.binaries then
            res.binaries = cli.binaries
            res.bin_map = cli.bin_map
        end
        return res
    end,
    formal_install = function(ctx)
        local ver = tostring(ctx.version or "8.13.0")
        local mode = tostring(ctx.mode or "source")
        local vfs = ctx.fs
        local fprefix = ctx.final_prefix or ctx.prefix
        if mode == "external" then
            if ctx.faults and ctx.faults.host_pkg_drifted then
                error("E_EXTERNAL_TOOL_MISSING: virtual external curl binary missing on host")
            end
            ctx.intent.record("probe_external", ctx.name, { binary = "curl", resolved = "/__gcpkg_sim__/bin/curl" }, "ok")
            local stageBin = util.join(ctx.prefix, "bin")
            local finalBin = util.join(fprefix, "bin")
            vfs.mkdirs(stageBin)
            vfs.write(util.join(stageBin, "curl"), "#!/bin/sh\nexec '/__gcpkg_sim__/bin/curl' \"$@\"\n")
            return { scope = "system", portable = false, binaries = { finalBin }, bin_map = { curl = util.join(finalBin, "curl") }, exports_link_artifacts = false }
        end
        if mode ~= "source" and ctx.mode_def and ctx.mode_def.channel then
            local pkg = ctx.mode_def.channel.package or "curl"
            if ctx.faults and ctx.faults.host_pkg_drifted then
                error("E_SYSTEM_PACKAGE_DRIFT: virtual host package '" .. tostring(pkg) .. "' drifted")
            end
            if ctx.mode_def.mutates_host == true and ctx.target_facts and ctx.target_facts.allow_host_install == false then
                error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkg) .. "' via " .. tostring(mode) .. " requires --allow-host-install")
            end
            ctx.intent.record("channel_install", ctx.name, { mode = mode, package = pkg }, "ok")
            vfs.mkdirs(util.join(ctx.prefix, "include", "curl"))
            vfs.mkdirs(util.join(ctx.prefix, "lib"))
            vfs.mkdirs(util.join(ctx.prefix, "bin"))
            vfs.write(util.join(ctx.prefix, "include", "curl", "curl.h"), "/* formal channel header */\n")
            vfs.write(util.join(ctx.prefix, "lib", "libcurl.so"), "ELF-FORMAL-LIBCURL")
            vfs.write(util.join(ctx.prefix, "bin", "curl"), "ELF-FORMAL-CURL")
            return {
                scope = "system", portable = false, linkage = "shared",
                includes = { util.join(fprefix, "include") },
                libdirs = { util.join(fprefix, "lib") },
                libs = { "curl" },
                binaries = { util.join(fprefix, "bin") },
                bin_map = { curl = util.join(fprefix, "bin", "curl") },
            }
        end
        ctx.intent.record("umbrella_compose", ctx.name, { version = ver, members = { "ports/curl/libcurl", "ports/curl/cli" } }, "ok")
        local metaDir = util.join(ctx.prefix, "share", "gcpkg")
        vfs.mkdirs(metaDir)
        vfs.write(util.join(metaDir, "umbrella.txt"), "ports/curl " .. ver .. "\n")
        local res = { meta_only = true, includes = {}, libdirs = {}, libs = {}, binaries = {} }
        local lib = ctx.dep("ports/curl/libcurl")
        if lib then
            res.includes = lib.includes or {}
            res.libdirs = lib.libdirs or {}
            res.libs = lib.libs or {}
            res.defines = lib.defines
            res.linkage = lib.linkage
            res.cmake_package = lib.cmake_package
            res.cmake_target = lib.cmake_target
            res.pc_name = lib.pc_name
            if lib.prefix then
                res.pkgconfig_dirs = { util.join(lib.prefix, "lib", "pkgconfig") }
            end
        end
        local cli = ctx.dep("ports/curl/cli")
        if cli and cli.binaries then
            res.binaries = cli.binaries
            res.bin_map = cli.bin_map
        end
        return res
    end,
}
