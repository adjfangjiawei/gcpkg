-- Linux Bubblewrap Sandbox CLI (`ports/bubblewrap`) (Boundary #69, Redline 6).
-- ZERO Meson / Python / Ninja: pure atomic C compilation of the 4 upstream C units
-- (`bubblewrap.c`, `bind-mount.c`, `network.c`, `utils.c`) linking atomic `sys-ports/libcap--kernel/libcap`.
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
        elseif ctx.mode == "apt" or ctx.mode == "dnf" or ctx.mode == "pacman" then
            local chSpec = ctx.mode_def and ctx.mode_def.channel or {}
            local ch = ctx.use(chSpec.provider or ("plugins/channels/" .. ctx.mode))
            return ch.install(ctx, chSpec, { version_range = ctx.doc and ctx.doc.version_range })
        end

        local fs = ctx.fs
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local ver = tostring(ctx.version or "0.11.0")
        atomic.check_version_range(ctx.name, ver, "0.4.0", "1.99.99")

        local capDep = assert(ctx.dep("sys-ports/libcap--kernel/libcap"),
            "ports/bubblewrap: missing sys-ports/libcap--kernel/libcap")
        local capLib = assert(atomic.find_dep_lib(capDep, { "cap" }),
            "ports/bubblewrap: missing libcap archive/shared library")

        local srcDir = recipe.acquire_source(ctx)
        local genDir = util.join(ctx.build_dir, "gen")
        fs.mkdirs(genDir)
        local cfgLines = {
            "#ifndef GCPKG_BUBBLEWRAP_CONFIG_H",
            "#define GCPKG_BUBBLEWRAP_CONFIG_H",
            '#define PACKAGE_STRING "bubblewrap ' .. ver .. '"',
        }
        if type(ctx.has_feature) == "function" and ctx.has_feature("require-userns") then
            cfgLines[#cfgLines + 1] = "#define ENABLE_REQUIRE_USERNS 1"
        end
        cfgLines[#cfgLines + 1] = "#endif"
        fs.write(util.join(genDir, "config.h"), table.concat(cfgLines, "\n") .. "\n")

        local sources = {}
        for _, rel in ipairs({ "bubblewrap.c", "bind-mount.c", "network.c", "utils.c" }) do
            local p = util.join(srcDir, rel)
            assert(fs.isfile(p), "ports/bubblewrap: missing " .. rel)
            sources[#sources + 1] = p
        end

        local incDirs = { genDir, srcDir }
        for _, inc in ipairs(capDep.includes or {}) do incDirs[#incDirs + 1] = inc end

        atomic.build_atomic_exe(ctx, {
            exe_name = "bwrap",
            version = ver,
            languages = "C",
            sources = sources,
            include_dirs = incDirs,
            defines = { "_GNU_SOURCE" },
            cflags = { "-std=gnu11", "-Wall", "-Wextra" },
            link_libs = { capLib },
            dep_keys = capDep.key and { capDep.key } or {},
        })

        local binDir = util.join(ctx.prefix, "bin")
        return {
            binaries = { binDir },
            bin_map = { bwrap = util.join(binDir, "bwrap") },
            exports_link_artifacts = false,
        }
    end,
}
