-- Atomic `ports/pkgconf/libpkgconf` (Boundaries #32 & #48):
-- Direct `plugins/systems/cc[bootstrap]` compilation of `libpkgconf/*.c` with minimal config.h:
-- ZERO Autotools, ZERO `post_install fs.rm`, ZERO pkgconf bootstrap cycle, <1s build!
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    formal_install = function(ctx)
        local vfs = ctx.fs
        local rt = ctx.runtime or {}
        if ctx.sim and ctx.mode_def and ctx.mode_def.source then
            ctx.sim:fetch_source(ctx.mode_def.source.url or "virtual://pkgconf", ctx.mode_def.source.sha256, {
                cached = (ctx.mode_def.source.sha256 ~= nil and ctx.mode_def.source.sha256 ~= "" and not (ctx.faults and ctx.faults.network_down)),
            })
        end
        local isShared = (ctx.features and ctx.features.shared == true)
        local libDir = util.join(ctx.prefix, "lib")
        local incDir = util.join(ctx.prefix, "include", "pkgconf", "libpkgconf")
        vfs.mkdirs(libDir); vfs.mkdirs(incDir)
        local libFile = isShared and ((rt.os == "windows") and "pkgconf.dll" or ((rt.os == "macos") and "libpkgconf.5.dylib" or "libpkgconf.so.5.0.0")) or "libpkgconf.a"
        vfs.write(util.join(libDir, libFile), "VIRTUAL_C_LIB:libpkgconf@" .. tostring(ctx.version))
        vfs.write(util.join(incDir, "libpkgconf.h"), "// formal libpkgconf header\n")
        local finalPfx = ctx.final_prefix or ctx.prefix
        ctx.record_effect("formal.libpkgconf_build", { shared = isShared, os = rt.os, libc = rt.libc })
        return {
            linkage = isShared and "shared" or "static",
            includes = { util.join(finalPfx, "include"), util.join(finalPfx, "include", "pkgconf") },
            libdirs = { util.join(finalPfx, "lib") },
            libs = { "pkgconf" },
            abi_requirements = { os = rt.os, arch = rt.arch, libc = rt.libc, min_glibc = (rt.libc == "glibc") and rt.max_glibc or nil },
        }
    end,
    build = function(ctx)
        local fs = ctx.fs
        local acq = ctx.use("plugins/acquire/source-acquire")
        local ccSys = ctx.use("plugins/systems/cc")
        local facts = yaml.parse(fs.read(util.join(ctx.port_dir, "facts.yaml")) or "") or {}

        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })

        local cfgDir = util.join(ctx.build_dir, "cfg")
        local cfgLibDir = util.join(cfgDir, "libpkgconf")
        fs.mkdirs(cfgLibDir)
        local finalPfx = ctx.final_prefix or ctx.prefix
        local isShared = (ctx.features and ctx.features.shared == true)
        local cfgH = string.format([[
#pragma once
#define PACKAGE_NAME "pkgconf"
#define PACKAGE_VERSION "%s"
#define PACKAGE_BUGREPORT "https://todo.sr.ht/~kaniini/pkgconf"
#define SYSTEM_LIBDIR "%s/lib"
#define SYSTEM_INCLUDEDIR "%s/include"
#define PKG_DEFAULT_PATH "%s/lib/pkgconfig:%s/share/pkgconfig"
#define PERSONALITY_PATH "%s/lib/pkgconfig/personality.d:%s/share/pkgconfig/personality.d"
#define HAVE_STRNDUP 1
#define HAVE_DECL_STRNDUP 1
#define HAVE_STRDUP 1
#define HAVE_STRNCASECMP 1
#define HAVE_STRCASECMP 1
#if defined(__APPLE__) || defined(__FreeBSD__) || defined(__OpenBSD__) || defined(__NetBSD__) || !defined(__GLIBC__) || (__GLIBC__ > 2 || (__GLIBC__ == 2 && __GLIBC_MINOR__ >= 38))
#define HAVE_STRLCPY 1
#define HAVE_STRLCAT 1
#define HAVE_DECL_STRLCPY 1
#define HAVE_DECL_STRLCAT 1
#endif
]], ctx.version, finalPfx, finalPfx, finalPfx, finalPfx, finalPfx, finalPfx)
        fs.write(util.join(cfgLibDir, "config.h"), cfgH)

        local sources = {}
        for _, rel in ipairs(facts.sources or {}) do
            local p = util.join(srcDir, rel)
            if fs.isfile(p) then sources[#sources + 1] = p end
        end

        local defs = { "_DEFAULT_SOURCE", "LIBPKGCONF_EXPORT" }
        if not isShared then defs[#defs + 1] = "PKGCONFIG_IS_STATIC" end

        local libDir = util.join(ctx.prefix, "lib")
        local incDir = util.join(ctx.prefix, "include", "pkgconf", "libpkgconf")
        fs.mkdirs(libDir)
        fs.mkdirs(incDir)

        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local ccOpts = {
            sources = sources,
            includes = { cfgDir, srcDir },
            defines = defs,
            flags = { "-std=c99", "-O2" },
            pic = true,
            cwd = srcDir,
            build_dir = ctx.build_dir,
            exec = ctx.exec,
            env = ctx.env,
            log = ctx.log,
        }
        if isShared then
            if targetOs == "macos" then
                ccOpts.output = util.join(libDir, "libpkgconf.5.dylib")
                ccOpts.soname = "libpkgconf.5.dylib"
                ccOpts.rpaths = { "@loader_path" }
                ccSys.shared_lib(ccOpts)
                fs.symlink("libpkgconf.5.dylib", util.join(libDir, "libpkgconf.dylib"))
            elseif targetOs == "windows" then
                ccOpts.output = util.join(libDir, "pkgconf.dll")
                ccSys.shared_lib(ccOpts)
            else
                ccOpts.output = util.join(libDir, "libpkgconf.so.5.0.0")
                ccOpts.soname = "libpkgconf.so.5"
                ccOpts.rpaths = { "$ORIGIN" }
                ccSys.shared_lib(ccOpts)
                fs.symlink("libpkgconf.so.5.0.0", util.join(libDir, "libpkgconf.so.5"))
                fs.symlink("libpkgconf.so.5", util.join(libDir, "libpkgconf.so"))
            end
        else
            ccOpts.output = util.join(libDir, "libpkgconf.a")
            ccSys.static_lib(ccOpts)
        end

        -- Install public headers cleanly into `<prefix>/include/pkgconf/libpkgconf/`
        for _, rel in ipairs(facts.headers or {}) do
            local src = (rel == "libpkgconf/config.h") and util.join(cfgLibDir, "config.h") or util.join(srcDir, rel)
            if fs.isfile(src) then
                fs.copy(src, util.join(incDir, util.basename(rel)))
            end
        end

        -- Emit relocatable `${pcfiledir}/../..` pkg-config file
        local pcDir = util.join(libDir, "pkgconfig")
        fs.mkdirs(pcDir)
        fs.write(util.join(pcDir, "libpkgconf.pc"), string.format([[
prefix=${pcfiledir}/../..
exec_prefix=${prefix}
libdir=${exec_prefix}/lib
includedir=${prefix}/include/pkgconf

Name: libpkgconf
Description: a library for accessing and manipulating development framework configuration
Version: %s
Libs: -L${libdir} -lpkgconf
Cflags: -I${includedir}
]], ctx.version))

        return {
            linkage = isShared and "shared" or "static",
            includes = { util.join(ctx.prefix, "include"), util.join(ctx.prefix, "include", "pkgconf") },
            libdirs = { libDir },
            libs = { "pkgconf" },
        }
    end,
}
