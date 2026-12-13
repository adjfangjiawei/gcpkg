-- Python Build-System Plugin (Boundary #61: Hermetic --no-build-isolation --no-index Default).
-- Resolves `python3` strictly from `ports/python` (ZERO bare host fallback, ZERO $HOME pip cache).
local util = require("gcpkg.util")

local SITE_SUBDIR = "lib/python3/site-packages"

local function find_dep_bin(fs, dep, names)
    if not dep then return nil end
    if type(dep.bin_map) == "table" then
        for _, n in ipairs(names) do
            if dep.bin_map[n] and fs.isfile(dep.bin_map[n]) then return dep.bin_map[n] end
        end
    end
    if dep.prefix then
        for _, n in ipairs(names) do
            local cand = util.join(dep.prefix, "bin", n)
            if fs.isfile(cand) then return cand end
        end
    end
    return nil
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local isWin = (util.path_sep() == ";")

        local function resolve_python(o)
            if o and type(o.python) == "string" and o.python ~= "" then return o.python end
            local bin = find_dep_bin(fs, scope:dep("ports/python"),
                isWin and { "python.exe", "python3.exe", "python" } or { "python3", "python" })
            if bin then return bin end
            error("E_HOST_TOOL_FORBIDDEN: python binary not found in installed ports/python")
        end

        local function all(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local pythonBin = resolve_python(o)
            local src = assert(o.src, "python.all: missing src")
            local prefix = assert(o.prefix, "python.all: missing prefix")
            local buildDir = o.build_dir or util.join(src, ".py-build")
            local site = util.join(prefix, SITE_SUBDIR)
            local pipCache = util.join(buildDir, ".pip-cache")
            local xdgCache = util.join(buildDir, ".xdg-cache")
            local tmpDir = util.join(buildDir, "tmp")
            fs.mkdirs(site)
            fs.mkdirs(pipCache)
            fs.mkdirs(xdgCache)
            fs.mkdirs(tmpDir)

            local jobsStr = tostring(math.max(1, math.floor(tonumber(o.jobs) or 4)))
            local cfgPath = util.join(buildDir, "distutils_parallel.cfg")
            fs.write(cfgPath, "[build_ext]\nparallel = " .. jobsStr .. "\n")

            local env = util.merge(o.env or {}, {
                PIP_CACHE_DIR = pipCache,
                XDG_CACHE_HOME = xdgCache,
                DIST_EXTRA_CONFIG = cfgPath,
                TMPDIR = tmpDir,
                NPY_NUM_BUILD_JOBS = jobsStr,
                CMAKE_BUILD_PARALLEL_LEVEL = jobsStr,
                MAX_JOBS = jobsStr,
                PIP_DISABLE_PIP_VERSION_CHECK = "1",
            })
            if o.allow_network_build ~= true then
                env.PIP_NO_INDEX = "1"
            end
            if o.version and tostring(o.version) ~= "" then
                local ver = tostring(o.version):gsub("^[vV]", "")
                env.SETUPTOOLS_SCM_PRETEND_VERSION = env.SETUPTOOLS_SCM_PRETEND_VERSION or ver
                env.VCS_VERSIONING_PRETEND_VERSION = env.VCS_VERSIONING_PRETEND_VERSION or ver
            end

            local mode = o.mode
            if not mode or mode == "" then
                mode = (fs.isfile(util.join(src, "pyproject.toml")) or not fs.isfile(util.join(src, "setup.py")))
                    and "pip" or "setup"
            end

            local binaries = {}
            if mode == "pip" then
                local cmd = { pythonBin, "-m", "pip", "install", "--no-deps" }
                if o.allow_network_build ~= true then
                    cmd[#cmd + 1] = "--no-build-isolation"
                    cmd[#cmd + 1] = "--no-index"
                elseif o.no_isolation then
                    cmd[#cmd + 1] = "--no-build-isolation"
                end
                cmd[#cmd + 1] = "--target"
                cmd[#cmd + 1] = site
                cmd[#cmd + 1] = "."
                for _, a in ipairs(o.args or {}) do cmd[#cmd + 1] = tostring(a) end
                exec(cmd, { cwd = src, log = o.log, env = env })

                local siteBin = util.join(site, "bin")
                if fs.isdir(siteBin) then
                    local prefixBin = util.join(prefix, "bin")
                    fs.mkdirs(prefixBin)
                    for _, name in ipairs(fs.listdir(siteBin) or {}) do
                        local srcBin = util.join(siteBin, name)
                        local dstBin = util.join(prefixBin, name)
                        if fs.isfile(srcBin) then
                            fs.copy(srcBin, dstBin)
                            if not isWin then pcall(fs.chmod, dstBin, 493) end
                        end
                    end
                    binaries[#binaries + 1] = prefixBin
                end
            else
                local buildCmd = { pythonBin, "setup.py", "build" }
                for _, a in ipairs(o.args or {}) do buildCmd[#buildCmd + 1] = tostring(a) end
                exec(buildCmd, { cwd = src, log = o.log, env = env })
                exec({
                    pythonBin, "setup.py", "install",
                    "--prefix=" .. prefix,
                    "--install-lib=" .. site,
                    "--single-version-externally-managed",
                    "--record=" .. util.join(prefix, "install-record.txt"),
                }, { cwd = src, log = o.log, env = env })
                local prefixBin = util.join(prefix, "bin")
                if fs.isdir(prefixBin) then binaries[#binaries + 1] = prefixBin end
            end

            return { pythonpath = { site }, libdirs = {}, includes = {}, binaries = binaries }
        end

        local function run_recipe(spec, ctx, h)
            local opt = ctx.options or {}
            local mopts = ctx.manifest_options or {}
            local cfg = spec.python or {}
            local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
            local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args or {}, mopts.override_args or {})
            return all({
                src = srcDir,
                build_dir = ctx.build_dir,
                version = ctx.version,
                prefix = ctx.prefix,
                exec = ctx.exec,
                log = ctx.log,
                jobs = opt.jobs or ctx.jobs,
                env = ctx.env,
                mode = cfg.mode,
                python = cfg.python,
                args = h.apply_args(rawArgs, opt),
                no_isolation = cfg.no_isolation,
                allow_network_build = opt.allow_network_build or ctx.allow_network_build,
            })
        end

        local api = {
            name = "python",
            priority = 80,
            markers = { "pyproject.toml", "setup.py" },
            resolve_python = resolve_python,
            all = all,
            run_recipe = run_recipe,
        }
        return {
            api = api,
            services = {
                build_systems = {
                    python = { name = "python", impl = api, priority = 80 },
                },
            },
        }
    end,
}
