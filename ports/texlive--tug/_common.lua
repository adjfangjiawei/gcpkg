-- Unified Lightweight Atomic Build Engine for `ports/texlive--tug/*` (Boundary #48).
-- `kpathsea`: direct `plugins/systems/cc` compilation of `texk/kpathsea/*.c` (~40 .c files, zero recursive configure!).
-- TeX engines (`pdftex`, `xetex`, `luatex`, `dvisvgm`, `tlmgr`): targeted `extract_paths` + isolated subdir build
-- linking store-managed `kpathsea`, `zlib`, `libpng`, `freetype`, `harfbuzz`, `icu4c`, `cairo`, `pixman`, `gmp`, `mpfr`.
local util = require("gcpkg.util")

local M = {}

M.VERSION_MIN = "20230313"
M.VERSION_MAX = "20279999"

local function find_dep_prefix(ctx, shortName)
    for _, dm in ipairs(ctx.deps() or {}) do
        if dm.name == shortName or dm.name == ("ports/" .. shortName) or (dm.name and dm.name:match("/" .. shortName .. "$")) then
            return dm.prefix
        end
    end
    return nil
end

function M.kpathsea()
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local ch = ctx.use(ctx.mode_def.channel.provider)
                local fn = ch.install or ch.install_pkg
                return fn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            end
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local ccSys = ctx.use("plugins/systems/cc")
            local acq = ctx.use("plugins/acquire/source-acquire")
            local prof = tc.target_profile(ctx.target_facts)

            local ver = tostring(ctx.version or "20250308")
            atomic.check_version_range(ctx.name or "kpathsea", ver, M.VERSION_MIN, M.VERSION_MAX)
            local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
            })

            local kpDir = util.join(srcDir, "texk", "kpathsea")
            local cfgDir = util.join(ctx.build_dir, "cfg", "kpathsea")
            fs.mkdirs(cfgDir)
            fs.write(util.join(cfgDir, "c-auto.h"), string.format([[
#pragma once
#define KPSEVERSION "kpathsea version 6.4.1 (%s)"
#define HAVE_UNISTD_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STRING_H 1
#define HAVE_STRINGS_H 1
#define HAVE_ASSERT_H 1
#define HAVE_FLOAT_H 1
#define HAVE_LIMITS_H 1
#define HAVE_PWD_H 1
#define HAVE_SYS_PARAM_H 1
#define HAVE_SYS_STAT_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_GETCWD 1
#define HAVE_PUTENV 1
#define HAVE_STRCASECMP 1
#define HAVE_STRSTR 1
#define HAVE_STRTOL 1
#define MAKE_TEX_MF_BY_DEFAULT 0
#define MAKE_TEX_PK_BY_DEFAULT 0
#define MAKE_TEX_TFM_BY_DEFAULT 0
#define MAKE_TEX_FMT_BY_DEFAULT 0
]], ver))
            fs.write(util.join(cfgDir, "paths.h"), '#pragma once\n#define DEFAULT_TEXMFMAIN "$SELFAUTOPARENT/share/texmf-dist"\n#define DEFAULT_TEXMFDIST "$SELFAUTOPARENT/share/texmf-dist"\n#define DEFAULT_TEXMFCNF "{$SELFAUTOLOC,$SELFAUTODIR,$SELFAUTOPARENT}/share/texmf-dist/web2c"\n')

            local exclude = {
                ["kpsewhich.c"] = true, ["kpseaccess.c"] = true, ["kpsereadlink.c"] = true,
                ["kpsestat.c"] = true, ["win32lib.c"] = true, ["knj.c"] = true, ["mingw32.c"] = true,
            }
            local sources = {}
            for _, fn in ipairs(fs.listdir(kpDir) or {}) do
                if fn:match("%.c$") and not exclude[fn] and not fn:match("^test") then
                    sources[#sources + 1] = util.join(kpDir, fn)
                end
            end
            table.sort(sources)

            local isShared = (ctx.features and ctx.features.shared == true)
            local libDir = util.join(ctx.prefix, "lib")
            local incDir = util.join(ctx.prefix, "include", "kpathsea")
            fs.mkdirs(libDir)
            fs.mkdirs(incDir)

            local libNames = atomic.shared_lib_names("kpathsea", "6.4.1", "6", prof.os)
            local ccOpts = {
                sources = sources,
                includes = { util.join(ctx.build_dir, "cfg"), util.join(srcDir, "texk"), kpDir },
                defines = { "HAVE_CONFIG_H", "MAKE_KPSE_DLL", "_GNU_SOURCE" },
                flags = { "-std=gnu11", "-O2" },
                pic = true,
                cwd = kpDir,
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

            for _, fn in ipairs(fs.listdir(kpDir) or {}) do
                if fn:match("%.h$") then fs.copy(util.join(kpDir, fn), util.join(incDir, fn)) end
            end
            fs.copy(util.join(cfgDir, "c-auto.h"), util.join(incDir, "c-auto.h"))
            fs.copy(util.join(cfgDir, "paths.h"), util.join(incDir, "paths.h"))

            atomic.write_cmake_config({
                prefix = ctx.prefix, package = "Kpathsea", target = "TeXLive::kpathsea",
                version = ver, kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and libNames.real or libNames.static),
                soname = isShared and libNames.soname or nil,
            })
            atomic.write_pc({
                prefix = ctx.prefix, name = "kpathsea", description = "TeX Live path-searching library",
                version = ver, libs = { "-lkpathsea" },
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { util.join(ctx.prefix, "include") },
                libdirs = { libDir },
                libs = { "kpathsea" },
                cmake_package = "Kpathsea", cmake_target = "TeXLive::kpathsea", pc_name = "kpathsea",
            }
        end,
    }
end

function M.define_component(spec)
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local ch = ctx.use(ctx.mode_def.channel.provider)
                local fn = ch.install or ch.install_pkg
                return fn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            end
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local autotools = ctx.use("plugins/systems/autotools")
            local acq = ctx.use("plugins/acquire/source-acquire")
            local tc = ctx.use("plugins/toolchain/c-toolchain")

            atomic.check_version_range(ctx.name or spec.component, ctx.version or "20250308", M.VERSION_MIN, M.VERSION_MAX)
            local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
            })
            local tcEnv = tc.build_env(ctx)
            ctx.env = util.merge(ctx.env or {}, tcEnv, { PATH = (ctx.env and ctx.env.PATH) or tcEnv.PATH })

            local cfgArgs = { "--disable-native-texlive-build", "--disable-multiplatform", "--without-x" }
            local function add_sys(depName, flagBase)
                local p = find_dep_prefix(ctx, depName)
                if p then
                    cfgArgs[#cfgArgs + 1] = "--with-system-" .. flagBase
                    cfgArgs[#cfgArgs + 1] = "--with-" .. flagBase .. "-includes=" .. util.join(p, "include")
                    cfgArgs[#cfgArgs + 1] = "--with-" .. flagBase .. "-libdir=" .. util.join(p, "lib")
                end
            end
            add_sys("kpathsea", "kpathsea")
            add_sys("zlib--madler", "zlib")
            add_sys("libpng--pnggroup", "libpng")
            add_sys("freetype", "freetype2")
            add_sys("harfbuzz", "harfbuzz")
            add_sys("icu4c--unicode-org", "icu")
            add_sys("cairo--freedesktop", "cairo")
            add_sys("pixman--freedesktop", "pixman")
            add_sys("gmp--gmplib", "gmp")
            add_sys("mpfr--gnu", "mpfr")
            for _, a in ipairs(spec.enable or {}) do cfgArgs[#cfgArgs + 1] = a end
            for _, a in ipairs(spec.extra_args or {}) do cfgArgs[#cfgArgs + 1] = a end

            local subDir = spec.subdir and util.join(srcDir, spec.subdir) or srcDir
            local buildDir = util.join(ctx.build_dir, "tl-" .. spec.component)
            fs.mkdirs(buildDir)
            autotools.all({
                src = subDir,
                build_dir = buildDir,
                prefix = ctx.prefix,
                args = cfgArgs,
                exec = ctx.exec,
                env = ctx.env,
                log = ctx.log,
                jobs = ctx.jobs,
            })
            return { binaries = { util.join(ctx.prefix, "bin") }, exports_link_artifacts = false }
        end,
    }
end

function M.resolve_inputs(ctx)
    if ctx.has and ctx.has("plugins/recipe") then
        return ctx.use("plugins/recipe").resolve_inputs(ctx)
    end
end

return M
