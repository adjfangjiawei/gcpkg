-- D Language DUB build adapter. Isolates DUB_HOME inside the build directory,
-- prefers LLVM-based ldc2 (with LLD) or falls back to dmd, and installs artifacts.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local toolchain = require("gcpkg.toolchain")
local yaml = require("gcpkg.yaml")
local _ruleDir = _G.GCPKG_RULE_DIR
local _bsMeta = nil
local function bs_meta()
    if _bsMeta then return _bsMeta end
    if _ruleDir then
        local p = util.join(_ruleDir, "features.yaml")
        if fs.isfile(p) then
            local ok, parsed = pcall(yaml.parse, fs.read(p) or "")
            if ok and type(parsed) == "table" and type(parsed.build_system) == "table" then
                _bsMeta = parsed.build_system
                return _bsMeta
            end
        end
    end
    _bsMeta = {}
    return _bsMeta
end
local M = {}

local function matches_any(name, pats)
    for _, pat in ipairs(pats or {}) do
        if name:match(pat) then return true end
    end
    return false
end

local function collect_artifacts(dir, libdir, bindir, depth, isWin)
    if depth > 2 or not fs.isdir(dir) then return end
    local bm = bs_meta()
    local excl = {}
    for _, d in ipairs(bm.exclude_dirs or { ".git", ".dub", ".dub-build", ".dub-home" }) do excl[d] = true end
    local libPats = bm.lib_patterns or { "%.a$", "%.so$", "%.so%.[%d%.]+$", "%.dylib$", "%.lib$" }
    local winBinPats = bm.win_bin_patterns or { "%.exe$", "%.dll$" }
    for _, name in ipairs(fs.listdir(dir) or {}) do
        if not excl[name] then
            local p = util.join(dir, name)
            if fs.isdir(p) then
                collect_artifacts(p, libdir, bindir, depth + 1, isWin)
            elseif fs.isfile(p) then
                if matches_any(name, libPats) then
                    fs.copy(p, util.join(libdir, name))
                elseif (isWin and matches_any(name, winBinPats)) or
                       (not isWin and not name:match("%.") and not name:match("^dub")) then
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
    local compiler = o.compiler or bs_meta().default_compiler or "ldc2"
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
