-- Atomic `sys-ports/libseccomp--seccomp` (Boundary #48 — direct cc compilation of src/*.c, zero Autotools/CLI pruning).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local fs = ctx.fs
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local ccSys = ctx.use("plugins/systems/cc")
        local acq = ctx.use("plugins/acquire/source-acquire")
        local prof = tc.target_profile(ctx.target_facts)

        local ver = tostring(ctx.version or "2.6.0")
        local maj, min, pat = ver:match("^(%d+)%.(%d+)%.(%d+)")
        maj = maj or "2"; min = min or "6"; pat = pat or "0"
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
        })

        local cfgDir = util.join(ctx.build_dir, "cfg")
        fs.mkdirs(cfgDir)
        fs.write(util.join(cfgDir, "configure.h"), '#pragma once\n#define VERSION "' .. ver .. '"\n#define HAVE_LINUX_SECCOMP_H 1\n')
        local hdrIn = util.join(srcDir, "include", "seccomp.h.in")
        if fs.isfile(hdrIn) then
            atomic.render_config_h({
                template = hdrIn,
                macros = { VERSION_MAJOR = maj, VERSION_MINOR = min, VERSION_MICRO = pat },
                output = util.join(cfgDir, "seccomp.h"),
            })
        end

        local sources = {}
        local sDir = util.join(srcDir, "src")
        for _, fn in ipairs(fs.listdir(sDir) or {}) do
            if fn:match("%.c$") and not fn:match("^arch%-syscall%-") and fn ~= "arch-syscall-check.c" and fn ~= "arch-syscall-dump.c" then
                sources[#sources + 1] = util.join(sDir, fn)
            end
        end
        table.sort(sources)

        local isShared = (ctx.features and ctx.features.shared == true)
        local libDir = util.join(ctx.prefix, "lib")
        local incDir = util.join(ctx.prefix, "include")
        fs.mkdirs(libDir)
        fs.mkdirs(incDir)

        local libNames = atomic.shared_lib_names("seccomp", ver, maj, prof.os)
        local ccOpts = {
            sources = sources,
            includes = { cfgDir, util.join(srcDir, "include"), sDir },
            defines = { "_GNU_SOURCE", "HAVE_CONFIG_H" },
            flags = { "-std=gnu11", "-O2" },
            pic = true,
            cwd = srcDir,
            build_dir = ctx.build_dir,
            exec = ctx.exec,
            env = ctx.env,
            log = ctx.log,
        }
        if isShared then
            ccOpts.output = util.join(libDir, libNames.real)
            ccOpts.soname = libNames.soname
            ccOpts.rpaths = { (prof.os == "macos") and "@loader_path" or "$ORIGIN" }
            ccSys.shared_lib(ccOpts)
            if libNames.soname ~= libNames.real then fs.symlink(libNames.real, util.join(libDir, libNames.soname)) end
            if libNames.link ~= libNames.soname then fs.symlink(libNames.soname, util.join(libDir, libNames.link)) end
        else
            ccOpts.output = util.join(libDir, libNames.static)
            ccSys.static_lib(ccOpts)
        end

        if fs.isfile(util.join(cfgDir, "seccomp.h")) then
            fs.copy(util.join(cfgDir, "seccomp.h"), util.join(incDir, "seccomp.h"))
        end
        if fs.isfile(util.join(srcDir, "include", "seccomp-syscalls.h")) then
            fs.copy(util.join(srcDir, "include", "seccomp-syscalls.h"), util.join(incDir, "seccomp-syscalls.h"))
        end

        atomic.write_cmake_config({
            prefix = ctx.prefix, package = "libseccomp", target = "Seccomp::seccomp",
            version = ver, kind = isShared and "SHARED" or "STATIC",
            location = "lib/" .. (isShared and libNames.real or libNames.static),
            soname = isShared and libNames.soname or nil,
        })
        atomic.write_pc({
            prefix = ctx.prefix, name = "libseccomp", description = "Enhanced Seccomp Library",
            version = ver, libs = { "-lseccomp" },
        })
        return {
            linkage = isShared and "shared" or "static",
            includes = { incDir }, libdirs = { libDir }, libs = { "seccomp" },
            cmake_package = "libseccomp", cmake_target = "Seccomp::seccomp", pc_name = "libseccomp",
        }
    end,
}
