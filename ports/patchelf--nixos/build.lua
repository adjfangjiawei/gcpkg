-- patchelf Software Port (`ports/patchelf--nixos`) — ZERO Autotools pure-C++17 atomic build (Redline 6).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.mode ~= "source" then return nil end
        return ctx.use("plugins/recipe").resolve_inputs(ctx)
    end,
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        elseif ctx.mode == "apt" or ctx.mode == "dnf" or ctx.mode == "brew" or ctx.mode == "pacman" then
            local chSpec = ctx.mode_def and ctx.mode_def.channel or {}
            local ch = ctx.use(chSpec.provider or ("plugins/channels/" .. ctx.mode))
            return ch.install(ctx, chSpec, { version_range = ctx.doc and ctx.doc.version_range })
        end

        local fs = ctx.fs
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local prof = tc.target_profile(ctx.target_facts)
        local ver = tostring(ctx.version or "0.18.0")
        atomic.check_version_range(ctx.name, ver, "0.14.0", "1.99.99")

        local srcDir = recipe.acquire_source(ctx)
        local patchelfCc = util.join(srcDir, "src", "patchelf.cc")
        assert(fs.isfile(patchelfCc), "ports/patchelf--nixos: missing src/patchelf.cc")

        atomic.build_atomic_exe(ctx, {
            exe_name = "patchelf",
            version = ver,
            languages = "CXX",
            sources = { patchelfCc },
            include_dirs = { util.join(srcDir, "src") },
            cflags = { "-std=c++17", "-Wall", "-Wextra" },
            defines = {
                "_FILE_OFFSET_BITS=64",
                'PACKAGE_STRING="patchelf ' .. ver .. '"',
            },
        })

        local ext = (prof.os == "windows") and ".exe" or ""
        local binDir = util.join(ctx.prefix, "bin")
        return {
            binaries = { binDir },
            bin_map = { patchelf = util.join(binDir, "patchelf" .. ext) },
            exports_link_artifacts = false,
        }
    end,
}
