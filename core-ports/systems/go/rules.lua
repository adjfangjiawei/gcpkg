-- Go build adapter. Builds Go binaries, C-archive (.a + .h), or C-shared
-- (.so + .h) libraries using the `golang` gcpkg tool port on PATH.
-- All Go caches (GOCACHE, GOMODCACHE, GOPATH) are kept inside the store/build
-- directory so nothing leaks to $HOME or relies on host packages.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

function M.all(o)
    local exec = o.exec or gcpkg.exec
    local go = o.go or "go"
    local src = o.src
    local prefix = o.prefix
    local bindir = util.join(prefix, "bin")
    local libdir = util.join(prefix, "lib")
    local incdir = util.join(prefix, "include")
    local cacheRoot = util.join(o.build_dir or src, ".gocache")
    fs.mkdirs(bindir)
    fs.mkdirs(cacheRoot)

    local env = util.merge(o.env or {}, {
        GOCACHE = util.join(cacheRoot, "build"),
        GOMODCACHE = util.join(cacheRoot, "mod"),
        GOPATH = util.join(cacheRoot, "gopath"),
    })
    if o.cgo ~= nil then
        env.CGO_ENABLED = o.cgo and "1" or "0"
    end

    local buildmode = o.buildmode or "default"
    local pkgs = o.packages
    if type(pkgs) == "string" then pkgs = { pkgs } end
    if type(pkgs) ~= "table" or #pkgs == 0 then pkgs = { "." } end

    local extra = {}
    for _, a in ipairs(o.args or {}) do
        extra[#extra + 1] = tostring(a)
    end
    local isDebug = o.build_type and tostring(o.build_type):lower() == "debug"

    if buildmode == "c-archive" or buildmode == "c-shared" then
        fs.mkdirs(libdir)
        fs.mkdirs(incdir)
        local libname = o.libname or o.name or "golib"
        local ext = (buildmode == "c-shared") and ".so" or ".a"
        local outLib = util.join(libdir, "lib" .. libname .. ext)
        local cmd = { go, "build", "-buildmode=" .. buildmode, "-o", outLib }
        for _, a in ipairs(extra) do cmd[#cmd + 1] = a end
        for _, p in ipairs(pkgs) do cmd[#cmd + 1] = tostring(p) end
        exec(cmd, { cwd = src, log = o.log, env = env })
        local genHdr = util.join(libdir, "lib" .. libname .. ".h")
        if fs.isfile(genHdr) then
            exec({ "mv", genHdr, util.join(incdir, libname .. ".h") },
                 { cwd = src, log = o.log, env = env })
        end
        return { includes = { incdir }, libdirs = { libdir }, binaries = { bindir } }
    end

    for _, pkg in ipairs(pkgs) do
        local outTarget = bindir
        if o.output and #pkgs == 1 then
            outTarget = util.join(bindir, o.output)
        end
        local cmd = { go, "build", "-o", outTarget }
        if not isDebug and o.strip ~= false then
            cmd[#cmd + 1] = "-trimpath"
        end
        for _, a in ipairs(extra) do cmd[#cmd + 1] = a end
        cmd[#cmd + 1] = tostring(pkg)
        exec(cmd, { cwd = src, log = o.log, env = env })
    end

    return { libdirs = {}, includes = {}, binaries = { bindir } }
end

-- Recipe plugin entrypoint: invoked generically by the gcpkg microkernel (`recipe.lua`).
function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.go or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args, mopts.override_args or {})
    local args = h.options.apply_args(rawArgs, opt)
    return M.all {
        name = spec.name, src = srcDir, build_dir = ctx.build_dir,
        prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
        env = ctx.env, args = args, build_type = h.build_type,
        go = cfg.go, packages = cfg.packages, output = cfg.output,
        buildmode = cfg.buildmode, libname = cfg.libname, cgo = cfg.cgo,
    }
end

return M
