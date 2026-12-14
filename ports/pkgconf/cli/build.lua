-- Atomic `ports/pkgconf/cli` (Boundaries #32 & #48):
-- Compiles `cli/*.c` via `plugins/systems/cc[bootstrap]` linking installed `ports/pkgconf/libpkgconf`,
-- with pure `$ORIGIN` relative RPATH and pure Lua `ctx.fs.symlink` (ZERO bare `ln -sf`!).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local fs = ctx.fs
        local dep = assert(ctx.dep("ports/pkgconf/libpkgconf"), "ports/pkgconf/cli requires ports/pkgconf/libpkgconf")
        local acq = ctx.use("plugins/acquire/source-acquire")
        local ccSys = ctx.use("plugins/systems/cc")

        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })

        local binDir = util.join(ctx.prefix, "bin")
        local cfgDir = util.join(ctx.build_dir, "cfg")
        local cfgLibDir = util.join(cfgDir, "libpkgconf")
        fs.mkdirs(binDir)
        fs.mkdirs(cfgLibDir)

        local finalPfx = ctx.final_prefix or ctx.prefix
        fs.write(util.join(cfgLibDir, "config.h"), string.format([[
#pragma once
#define PACKAGE_NAME "pkgconf"
#define PACKAGE_VERSION "%s"
#define PACKAGE_BUGREPORT "https://todo.sr.ht/~kaniini/pkgconf"
#define SYSTEM_LIBDIR "%s/lib"
#define SYSTEM_INCLUDEDIR "%s/include"
#define PKG_DEFAULT_PATH "%s/lib/pkgconfig:%s/share/pkgconfig"
#define PERSONALITY_PATH "%s/lib/pkgconfig/personality.d:%s/share/pkgconfig/personality.d"
#define HAVE_STRNDUP 1
#define HAVE_STRDUP 1
#define HAVE_STRNCASECMP 1
#define HAVE_STRCASECMP 1
]], ctx.version, finalPfx, finalPfx, finalPfx, finalPfx, finalPfx, finalPfx))

        local cliDir = util.join(srcDir, "cli")
        local sources = {}
        for _, f in ipairs({ "main.c", "getopt_long.c", "renderer-msvc.c" }) do
            local p = util.join(cliDir, f)
            if fs.isfile(p) then sources[#sources + 1] = p end
        end

        local depKey = util.basename(dep.prefix)
        local depLibDir = util.join(dep.prefix, "lib")
        local depIncDir = util.join(dep.prefix, "include", "pkgconf")
        local defs = { "_DEFAULT_SOURCE" }
        if dep.linkage ~= "shared" then defs[#defs + 1] = "PKGCONFIG_IS_STATIC" end

        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local exeExt = (targetOs == "windows") and ".exe" or ""
        local pkgConfExe = util.join(binDir, "pkgconf" .. exeExt)
        local rpaths = {}
        if targetOs == "macos" then
            rpaths = { "@loader_path/../lib", "@loader_path/../../" .. depKey .. "/lib" }
        elseif targetOs ~= "windows" then
            rpaths = { "$ORIGIN/../lib", "$ORIGIN/../../" .. depKey .. "/lib" }
        end

        ccSys.executable({
            sources = sources,
            includes = { cfgDir, depIncDir, srcDir },
            defines = defs,
            flags = { "-std=c99", "-O2" },
            libdirs = { depLibDir },
            libs = { "pkgconf" },
            rpaths = rpaths,
            cwd = srcDir,
            build_dir = ctx.build_dir,
            output = pkgConfExe,
            exec = ctx.exec,
            env = ctx.env,
            log = ctx.log,
        })

        local pkgConfigLink = util.join(binDir, "pkg-config" .. exeExt)
        if fs.isfile(pkgConfExe) and not fs.exists(pkgConfigLink) then
            if exeExt == "" then
                fs.symlink("pkgconf", pkgConfigLink)
            else
                fs.copy(pkgConfExe, pkgConfigLink)
            end
        end
        return { binaries = { binDir } }
    end,
}
