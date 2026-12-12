-- Shared atomic TeX Live build helper for `ports/texlive--tug/*`.
-- Compatible with upstream TeX Live 2023 .. 2027 source tarballs (`texlive-YYYYMMDD-source.tar.xz`).
--
-- Key atomic principles:
--   * Every subport runs configure with `--disable-all-pkgs --enable-<component>`
--     plus `--with-system-<lib>` flags pointing at store-managed third-party ports
--     (zlib, libpng, freetype2, harfbuzz, icu, cairo, pixman, gmp, mpfr, kpathsea),
--     never compiling bundled third-party copies or unrelated TeX engines.
--   * Static metadata (name, version, source, dependencies, channels) lives strictly
--     in each subport's `features.yaml`.
local atomic = require("gcpkg.atomic")
local autotools = require("gcpkg.build.autotools")
local recipe = require("gcpkg.recipe")
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

local M = {}

M.VERSION_MIN = "20230313"
M.VERSION_MAX = "20279999"

local function dep_prefix(ctx, name)
    local d = atomic.find_dep(ctx, name)
    return d and d.prefix or nil
end

function M.system_lib_args(ctx, opts)
    opts = opts or {}
    local args = {
        "--disable-native-texlive-build",
        "--disable-all-pkgs",
        "--disable-multiplatform",
        "--disable-xindy",
        "--without-x",
    }
    if opts.enable then
        for _, flag in ipairs(opts.enable) do
            args[#args + 1] = flag
        end
    end
    local function add_sys(depName, flagBase)
        local p = dep_prefix(ctx, depName)
        if p then
            args[#args + 1] = "--with-system-" .. flagBase
            args[#args + 1] = "--with-" .. flagBase .. "-includes=" .. util.join(p, "include")
            args[#args + 1] = "--with-" .. flagBase .. "-libdir=" .. util.join(p, "lib")
        end
    end
    add_sys("texlive--tug/kpathsea", "kpathsea")
    add_sys("zlib--madler", "zlib")
    add_sys("libpng--pnggroup", "libpng")
    add_sys("freetype", "freetype2")
    add_sys("harfbuzz", "harfbuzz")
    add_sys("icu4c--unicode-org", "icu")
    add_sys("cairo--freedesktop", "cairo")
    add_sys("pixman--freedesktop", "pixman")
    add_sys("gmp--gmplib", "gmp")
    add_sys("mpfr--gnu", "mpfr")
    return args
end

function M.define_component(spec)
    return recipe.define {
        kind = "autotools",
        channels = spec.channels,
        build = function(ctx)
            atomic.check_version_range(ctx.name or spec.component, ctx.version or "20250308",
                M.VERSION_MIN, M.VERSION_MAX)
            local cfgArgs = M.system_lib_args(ctx, { enable = spec.enable })
            for _, a in ipairs(spec.extra_args or {}) do
                cfgArgs[#cfgArgs + 1] = a
            end
            for _, a in ipairs(ctx.feature_args or {}) do
                cfgArgs[#cfgArgs + 1] = a
            end
            local subDir = spec.subdir and util.join(ctx.src, spec.subdir) or ctx.src
            local buildDir = util.join(ctx.build, "tl-" .. spec.component)
            fs.mkdirs(buildDir)
            return autotools.build(ctx, {
                src = subDir,
                build_dir = buildDir,
                configure_args = cfgArgs,
                exports = spec.exports or {
                    binaries = { util.join(ctx.prefix, "bin") },
                },
            })
        end,
    }
end

return M
