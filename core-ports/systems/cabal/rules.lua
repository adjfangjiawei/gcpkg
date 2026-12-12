-- Haskell Cabal build adapter. Isolates CABAL_DIR inside the build directory
-- and wires Clang/LLD (`-optl-fuse-ld=lld`) when building on ELF targets.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local toolchain = require("gcpkg.toolchain")
local M = {}

function M.all(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local cabal = o.cabal or "cabal"
    local src = assert(o.src, "cabal.all: missing src")
    local prefix = assert(o.prefix, "cabal.all: missing prefix")
    local buildDir = o.build_dir or util.join(src, "dist-newstyle")
    local cabalDir = util.join(buildDir, ".cabal")
    local bindir = util.join(prefix, "bin")
    local libdir = util.join(prefix, "lib")
    fs.mkdirs(cabalDir)
    fs.mkdirs(bindir)
    fs.mkdirs(libdir)

    local env = util.merge(o.env or {}, {
        CABAL_DIR = (o.env and o.env.CABAL_DIR and o.env.CABAL_DIR ~= "") and o.env.CABAL_DIR or cabalDir,
    })

    local cmd = {
        cabal, "v2-install",
        "--builddir=" .. buildDir,
        "--installdir=" .. bindir,
        "--install-method=copy",
        "--overwrite-policy=always",
    }
    local tgtOs = toolchain.target_os and toolchain.target_os() or gcpkg.sys.os()
    local lld = env.GCPKG_LINKER
    if (tgtOs == "linux" or tgtOs == "freebsd") and type(lld) == "string" and lld:lower():find("lld", 1, true) then
        cmd[#cmd + 1] = "--ghc-option=-optl-fuse-ld=" .. lld
    end
    for _, a in ipairs(o.args or {}) do
        cmd[#cmd + 1] = tostring(a)
    end
    exec(cmd, { cwd = src, log = o.log, env = env })
    return {
        includes = { util.join(prefix, "include") },
        libdirs = { libdir },
        binaries = { bindir },
    }
end

function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.cabal or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args, mopts.override_args or {})
    local args = h.options.apply_args(rawArgs, opt)
    return M.all {
        src = srcDir, build_dir = ctx.build_dir,
        prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
        env = ctx.env, args = args, cabal = cfg.cabal,
    }
end

return M
