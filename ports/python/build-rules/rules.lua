-- Python packaging adapter (setup.py / pip), driven exactly like every other
-- build system: exec through gcpkg so proxy env, compiler interception and the
-- build log all apply. Pure-Python packages produce no compile commands;
-- C extensions built by setuptools pick up CC/CXX from ctx.env and therefore
-- do land in the compile database.
--
-- Everything installs into <prefix>/lib/python3/site-packages. That path is
-- already collected by port.dependency_env() into PYTHONPATH for downstream
-- ports, and by project.lua for project builds.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

function M.all(o)
    local exec = o.exec or gcpkg.exec
    local python = o.python or "python3"
    local site = util.join(o.prefix, "lib", "python3", "site-packages")
    local jobs = tonumber(o.jobs) or (gcpkg and gcpkg.nproc and gcpkg.nproc()) or 8
    if jobs < 1 then jobs = 1 end
    local jobsStr = tostring(math.tointeger(math.floor(jobs)) or 8)

    -- Keep all pip/xdg/temp caches strictly inside the gcpkg store (never /root/.cache).
    local storeRoot = os.getenv("GCPKG_STORE")
    if not storeRoot or storeRoot == "" then
        storeRoot = util.dirname(util.dirname(o.prefix))
    end
    local cacheRoot = util.join(storeRoot, "cache")
    local pipCache = util.join(cacheRoot, "pip")
    local xdgCache = util.join(cacheRoot, "xdg")
    fs.mkdirs(pipCache)
    fs.mkdirs(xdgCache)

    local env = util.merge(o.env or {}, {
        PIP_CACHE_DIR = pipCache,
        XDG_CACHE_HOME = xdgCache,
        NPY_NUM_BUILD_JOBS = jobsStr,
        CMAKE_BUILD_PARALLEL_LEVEL = jobsStr,
        MAX_JOBS = jobsStr,
    })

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
        env = util.merge(env, {
            SETUPTOOLS_SCM_PRETEND_VERSION = env.SETUPTOOLS_SCM_PRETEND_VERSION or ver,
            VCS_VERSIONING_PRETEND_VERSION = env.VCS_VERSIONING_PRETEND_VERSION or ver,
        })
    end
    local function run(args, cwd)
        exec(args, { cwd = cwd or o.src, log = o.log, env = env })
    end
    run({ "mkdir", "-p", site })

    if o.mode == "pip" then
        -- --target is used instead of --prefix: pip's --prefix still nests
        -- packages under lib/pythonX.Y/site-packages, which would break the
        -- stable PYTHONPATH contract above.
        -- PEP 517 build isolation pulls setuptools/wheel into a temporary
        -- env (a freshly built CPython only bundles pip). Set
        -- no_isolation=true when the interpreter already has them.
        local cmd = { python, "-m", "pip", "install", "--no-deps" }
        if o.no_isolation then cmd[#cmd + 1] = "--no-build-isolation" end
        cmd[#cmd + 1] = "--target"; cmd[#cmd + 1] = site; cmd[#cmd + 1] = "."
        for _, a in ipairs(o.args or {}) do
            cmd[#cmd + 1] = tostring(a)
        end
        run(cmd)
        -- Promote console scripts placed in <site>/bin by pip --target into
        -- <prefix>/bin so ports declaring exports.binaries = { "@PREFIX@/bin" }
        -- actually expose their CLI entrypoints on PATH.
        local siteBin = util.join(site, "bin")
        if fs.isdir(siteBin) then
            local prefixBin = util.join(o.prefix, "bin")
            fs.mkdirs(prefixBin)
            for _, name in ipairs(fs.listdir(siteBin) or {}) do
                local srcBin = util.join(siteBin, name)
                local dstBin = util.join(prefixBin, name)
                if fs.isfile(srcBin) then
                    run({ "cp", "-af", srcBin, dstBin })
                    run({ "chmod", "+x", dstBin })
                end
            end
        end
    else
        local build = { python, "setup.py", "build" }
        for _, a in ipairs(o.args or {}) do
            build[#build + 1] = tostring(a)
        end
        run(build)
        run({ python, "setup.py", "install",
              "--prefix=" .. o.prefix,
              "--install-lib=" .. site,
              "--single-version-externally-managed",
              "--record=" .. util.join(o.prefix, "install-record.txt") })
    end
    return { pythonpath = { site }, libdirs = {}, includes = {} }
end

-- Recipe plugin entrypoint: invoked generically by the gcpkg microkernel (`recipe.lua`).
function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local cfg = spec.python or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local rawArgs = util.concat(util.deepcopy(cfg.args or {}), h.feature_args)
    local args = h.options.apply_args(rawArgs, opt)
    return M.all {
        src = srcDir, build_dir = ctx.build_dir, version = ctx.version,
        prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
        jobs = opt.jobs or ctx.jobs,
        env = ctx.env, mode = cfg.mode, python = cfg.python, args = args,
        no_isolation = cfg.no_isolation,
    }
end

return M
