-- Atomic `sys-ports/numactl/libnuma` (Boundary #48 — 6 .c files via direct cc, zero Autotools/pruning).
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

        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
        })

        local cfgDir = util.join(ctx.build_dir, "cfg")
        fs.mkdirs(cfgDir)
        fs.write(util.join(cfgDir, "config.h"), string.format([[
#pragma once
#define PACKAGE_VERSION "%s"
#define HAVE_ATTRIBUTE_SYMVER 1
#define HAVE_TLS 1
]], tostring(ctx.version or "2.0.19")))

        local sources = {}
        for _, fn in ipairs({ "libnuma.c", "syscall.c", "distance.c", "affinity.c", "sysfs.c", "rtnetlink.c" }) do
            local p = util.join(srcDir, fn)
            if fs.isfile(p) then sources[#sources + 1] = p end
        end

        local isShared = (ctx.features and ctx.features.shared == true)
        local libDir = util.join(ctx.prefix, "lib")
        local incDir = util.join(ctx.prefix, "include")
        fs.mkdirs(libDir)
        fs.mkdirs(incDir)

        local libNames = atomic.shared_lib_names("numa", "1.0.0", "1", prof.os)
        local ccOpts = {
            sources = sources,
            includes = { cfgDir, srcDir },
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

        for _, h in ipairs({ "numa.h", "numaif.h", "numacompat1.h" }) do
            local p = util.join(srcDir, h)
            if fs.isfile(p) then fs.copy(p, util.join(incDir, h)) end
        end

        atomic.write_cmake_config({
            prefix = ctx.prefix, package = "libnuma", target = "NUMA::numa",
            version = ctx.version, kind = isShared and "SHARED" or "STATIC",
            location = "lib/" .. (isShared and libNames.real or libNames.static),
            soname = isShared and libNames.soname or nil,
        })
        atomic.write_pc({
            prefix = ctx.prefix, name = "numa", description = "NUMA policy library",
            version = ctx.version, libs = { "-lnuma" },
        })
        return {
            linkage = isShared and "shared" or "static",
            includes = { incDir }, libdirs = { libDir }, libs = { "numa" },
            cmake_package = "libnuma", cmake_target = "NUMA::numa", pc_name = "numa",
        }
    end,
}
