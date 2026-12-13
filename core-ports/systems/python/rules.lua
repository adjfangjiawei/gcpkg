-- Python packaging adapter (setup.py / pip), driven exactly like every other
-- build system: exec through gcpkg so proxy env, compiler interception and the
-- build log all apply.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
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

function M.all(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local python = o.python or "python3"
    local src = assert(o.src, "python.all: missing src")
    local prefix = assert(o.prefix, "python.all: missing prefix")
    local bm = bs_meta()
    local site = util.join(prefix, bm.site_subdir or "lib/python3/site-packages")
    local jobs = tonumber(o.jobs) or (gcpkg and gcpkg.sys and gcpkg.sys.nproc and gcpkg.sys.nproc()) or 8
    if jobs < 1 then jobs = 1 end
    local jobsStr = tostring(math.tointeger(math.floor(jobs)) or 8)

    local pathsMod = require("gcpkg.paths")
    local okStore, storeRoot = pcall(pathsMod.store_root)
    if not okStore or not storeRoot or storeRoot == "" then
        storeRoot = gcpkg.sys.getenv("GCPKG_STORE")
    end
    if not storeRoot or storeRoot == "" then
        storeRoot = util.dirname(util.dirname(prefix))
    end
    local cacheRoot = util.join(storeRoot, "cache")
    local pipCache = util.join(cacheRoot, "pip")
    local xdgCache = util.join(cacheRoot, "xdg")
    fs.mkdirs(pipCache)
    fs.mkdirs(xdgCache)

    local env = util.merge(o.env or {}, {
        PIP_CACHE_DIR = pipCache,
        XDG_CACHE_HOME = xdgCache,
    })
    for _, k in ipairs(bm.parallel_env_vars or { "NPY_NUM_BUILD_JOBS", "CMAKE_BUILD_PARALLEL_LEVEL", "MAX_JOBS" }) do
        env[k] = jobsStr
    end

    if o.build_dir and o.build_dir ~= "" then
        fs.mkdirs(o.build_dir)
        local tmpDir = util.join(o.build_dir, "tmp")
        fs.mkdirs(tmpDir)
        local cfgPath = util.join(o.build_dir, "distutils_parallel.cfg")
        fs.write(cfgPath, "[build_ext]\nparallel = " .. jobsStr .. "\n")
        env.DIST_EXTRA_CONFIG = cfgPath
        env.TMPDIR = tmpDir
    end

    if o.version and tostring(o.version) ~= "" then
        local ver = tostring(o.version):gsub("^[vV]", "")
        for _, k in ipairs(bm.version_env_vars or { "SETUPTOOLS_SCM_PRETEND_VERSION", "VCS_VERSIONING_PRETEND_VERSION" }) do
            env[k] = env[k] or ver
        end
    end
    local function run(args, cwd)
        exec(args, { cwd = cwd or src, log = o.log, env = env })
    end
    fs.mkdirs(site)

    local mode = o.mode
    if not mode or mode == "" then
        if fs.isfile(util.join(src, "pyproject.toml")) or not fs.isfile(util.join(src, "setup.py")) then
            mode = "pip"
        else
            mode = "setup"
        end
    end

    local binaries = {}
    if mode == "pip" then
        local cmd = { python, "-m", "pip", "install", "--no-deps" }
        if o.no_isolation then cmd[#cmd + 1] = "--no-build-isolation" end
        cmd[#cmd + 1] = "--target"; cmd[#cmd + 1] = site; cmd[#cmd + 1] = "."
        for _, a in ipairs(o.args or {}) do
            cmd[#cmd + 1] = tostring(a)
        end
        run(cmd)
        local siteBin = util.join(site, "bin")
        if fs.isdir(siteBin) then
            local prefixBin = util.join(prefix, "bin")
            fs.mkdirs(prefixBin)
            for _, name in ipairs(fs.listdir(siteBin) or {}) do
                local srcBin = util.join(siteBin, name)
                local dstBin = util.join(prefixBin, name)
                if fs.isfile(srcBin) then
                    fs.copy(srcBin, dstBin)
                    if fs.chmod and gcpkg.sys.os() ~= "windows" then
                        fs.chmod(dstBin, 493)
                    end
                end
            end
            binaries[#binaries + 1] = prefixBin
        end
    else
        local build = { python, "setup.py", "build" }
        for _, a in ipairs(o.args or {}) do
            build[#build + 1] = tostring(a)
        end
        run(build)
        run({ python, "setup.py", "install",
              "--prefix=" .. prefix,
              "--install-lib=" .. site,
              "--single-version-externally-managed",
              "--record=" .. util.join(prefix, "install-record.txt") })
        local prefixBin = util.join(prefix, "bin")
        if fs.isdir(prefixBin) then binaries[#binaries + 1] = prefixBin end
    end
    return { pythonpath = { site }, libdirs = {}, includes = {}, binaries = binaries }
end

function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.python or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args or {}, mopts.override_args or {})
    local args = h.options.apply_args(rawArgs, opt)
    return M.all {
        src = srcDir, build_dir = ctx.build_dir, version = ctx.version,
        prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
        jobs = opt.jobs or ctx.jobs,
        env = ctx.env, mode = cfg.mode, python = cfg.python, args = args,
        no_isolation = cfg.no_isolation,
    }
end

function M.dependency_env(ordered, env, h)
    local dirs = {}
    for _, m in ipairs(ordered or {}) do
        if type(m.pythonpath) == "table" then
            for _, d in ipairs(m.pythonpath) do dirs[#dirs + 1] = d end
        end
        if m.prefix then
            local site = util.join(m.prefix, bs_meta().site_subdir or "lib/python3/site-packages")
            if fs.isdir(site) then dirs[#dirs + 1] = site end
        end
    end
    if #dirs > 0 then
        env.PYTHONPATH = h.prepend_path(env.PYTHONPATH or gcpkg.sys.getenv("PYTHONPATH"), dirs)
    end
end

return M
