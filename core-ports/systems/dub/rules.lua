-- D Language DUB build adapter. Isolates DUB_HOME inside the build directory,
-- prefers LLVM-based ldc2 (with LLD) or falls back to dmd, and installs artifacts.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local toolchain = require("gcpkg.toolchain")
local M = {}

local function collect_artifacts(dir, libdir, bindir, depth, isWin)
    if depth > 2 or not fs.isdir(dir) then return end
    for _, name in ipairs(fs.listdir(dir) or {}) do
        if name ~= ".git" and name ~= ".dub" and name ~= ".dub-build" and name ~= ".dub-home" then
            local p = util.join(dir, name)
            if fs.isdir(p) then
                collect_artifacts(p, libdir, bindir, depth + 1, isWin)
            elseif fs.isfile(p) then
                if name:match("%.a$") or name:match("%.so$") or name:match("%.so%.[%d%.]+$") or
                   name:match("%.dylib$") or name:match("%.lib$") then
                    fs.copy(p, util.join(libdir, name))
                elseif (isWin and (name:match("%.exe$") or name:match("%.dll$"))) or
                       (not isWin and not name:match("%.") and not name:match("^dub")) then
                    -- Check ELF/Mach-O executable magic via fs.read_head so we never copy scripts/READMEs.
                    local head = fs.read_head and fs.read_head(p, 4) or nil
                    if isWin or (head and (head:sub(1, 4) == "\127ELF" or head:sub(1, 4) == "\207\250\237\254" or head:sub(1, 4) == "\206\250\237\254")) then
                        fs.copy(p, util.join(bindir, name))
                        if not isWin and fs.chmod then fs.chmod(util.join(bindir, name), 493) end
                    end
                end
            end
        end
    end
end

function M.all(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local dub = o.dub or "dub"
    local src = assert(o.src, "dub.all: missing src")
    local prefix = assert(o.prefix, "dub.all: missing prefix")
    local buildDir = o.build_dir or util.join(src, ".dub-build")
    local dubHome = util.join(buildDir, ".dub-home")
    local bindir = util.join(prefix, "bin")
    local libdir = util.join(prefix, "lib")
    fs.mkdirs(dubHome)
    fs.mkdirs(bindir)
    fs.mkdirs(libdir)

    local env = util.merge(o.env or {}, {
        DUB_HOME = dubHome,
    })
    local isDebug = o.build_type and tostring(o.build_type):lower() == "debug"
    local compiler = o.compiler or "ldc2"
    local cmd = {
        dub, "build",
        "--build=" .. (isDebug and "debug" or "release"),
        "--compiler=" .. compiler,
    }
    local tgtOs = toolchain.target_os and toolchain.target_os() or gcpkg.sys.os()
    local lld = env.GCPKG_LINKER
    if (tgtOs == "linux" or tgtOs == "freebsd") and type(lld) == "string" and lld:lower():find("lld", 1, true) then
        local ldOpt = (compiler:lower():find("ldc", 1, true) and "-L=-fuse-ld=" or "-L-fuse-ld=") .. lld
        env.DFLAGS = ((env.DFLAGS or "") ~= "" and (env.DFLAGS .. " ") or "") .. ldOpt
    end
    for _, a in ipairs(o.args or {}) do
        cmd[#cmd + 1] = tostring(a)
    end
    exec(cmd, { cwd = src, log = o.log, env = env })

    collect_artifacts(src, libdir, bindir, 0, tgtOs == "windows")
    return {
        includes = { util.join(prefix, "include") },
        libdirs = { libdir },
        binaries = { bindir },
    }
end

function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.dub or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args, mopts.override_args or {})
    local args = h.options.apply_args(rawArgs, opt)
    return M.all {
        src = srcDir, build_dir = ctx.build_dir,
        prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
        env = ctx.env, args = args, build_type = h.build_type,
        dub = cfg.dub, compiler = cfg.compiler,
    }
end

return M
