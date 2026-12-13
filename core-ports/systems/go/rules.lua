-- Go build adapter. Builds Go binaries, C-archive (.a + .h), or C-shared
-- (.so/.dylib/.dll + .h) libraries using `toolchains/golang` on PATH.
-- All Go caches (GOCACHE, GOMODCACHE, GOPATH) are kept inside the store/build
-- directory so nothing leaks to $HOME or relies on host packages.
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

local function go_arch(a)
    a = tostring(a or ""):lower()
    return (bs_meta().arch_map or {})[a] or a
end

function M.all(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local go = o.go or "go"
    local src = assert(o.src, "go.all: missing src")
    local prefix = assert(o.prefix, "go.all: missing prefix")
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
    local tgtOs = (toolchain.target_os and toolchain.target_os()) or gcpkg.sys.os()
    if toolchain.is_cross and toolchain.is_cross() then
        local goos = (bs_meta().os_map or {})[tgtOs] or tgtOs
        if not env.GOOS then env.GOOS = goos end
        if not env.GOARCH then env.GOARCH = go_arch(toolchain.target_arch and toolchain.target_arch() or gcpkg.sys.arch()) end
    end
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
        local extMap = bs_meta().shared_ext_map or {}
        local sharedExt = extMap[tgtOs] or extMap.default or ".so"
        local ext = (buildmode == "c-shared") and sharedExt or ".a"
        local outLib = util.join(libdir, "lib" .. libname .. ext)
        local cmd = { go, "build", "-buildmode=" .. buildmode, "-o", outLib }
        for _, a in ipairs(extra) do cmd[#cmd + 1] = a end
        for _, p in ipairs(pkgs) do cmd[#cmd + 1] = tostring(p) end
        exec(cmd, { cwd = src, log = o.log, env = env })
        local genHdr = util.join(libdir, "lib" .. libname .. ".h")
        if fs.isfile(genHdr) then
            local dstHdr = util.join(incdir, libname .. ".h")
            if fs.rename then
                fs.rename(genHdr, dstHdr)
            else
                fs.copy(genHdr, dstHdr)
                pcall(fs.rm, genHdr)
            end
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
