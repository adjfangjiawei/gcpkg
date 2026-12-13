-- Go Build-System Plugin (Boundary #61: Hermetic GOPROXY=off Default + Explicit ports/golang).
local util = require("gcpkg.util")

local ARCH_MAP = {
    x86_64 = "amd64", amd64 = "amd64",
    aarch64 = "arm64", arm64 = "arm64",
    x86 = "386", i686 = "386", i386 = "386",
    riscv64 = "riscv64", ppc64le = "ppc64le",
    loongarch64 = "loong64", armv7 = "arm",
}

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
        local tc = scope:use("plugins/toolchain/c-toolchain")
        local isWin = (util.path_sep() == ";")

        local function resolve_go(o)
            if o and type(o.go) == "string" and o.go ~= "" then return o.go end
            local bin = find_dep_bin(fs, scope:dep("ports/golang"), isWin and { "go.exe", "go" } or { "go" })
            if bin then return bin end
            error("E_HOST_TOOL_FORBIDDEN: go binary not found in installed ports/golang")
        end

        local function all(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local goBin = resolve_go(o)
            local src = assert(o.src, "go.all: missing src")
            local prefix = assert(o.prefix, "go.all: missing prefix")
            local bindir = util.join(prefix, "bin")
            local libdir = util.join(prefix, "lib")
            local incdir = util.join(prefix, "include")
            local cacheRoot = util.join(o.build_dir or src, ".gocache")
            fs.mkdirs(bindir)
            fs.mkdirs(cacheRoot)

            local prof = o.profile or tc.target_profile(o)
            local env = util.merge(o.env or {}, {
                GOCACHE = util.join(cacheRoot, "build"),
                GOMODCACHE = util.join(cacheRoot, "mod"),
                GOPATH = util.join(cacheRoot, "gopath"),
                GOTOOLCHAIN = "local",
            })
            if o.allow_network_build ~= true then
                env.GOPROXY = "off"
                env.GOSUMDB = "off"
            end
            if tc.is_cross(prof, o.host_facts) then
                env.GOOS = env.GOOS or (prof.os == "macos" and "darwin" or prof.os)
                env.GOARCH = env.GOARCH or (ARCH_MAP[prof.arch] or prof.arch)
            end
            if o.cgo ~= nil then env.CGO_ENABLED = o.cgo and "1" or "0" end

            local buildmode = o.buildmode or "default"
            local pkgs = o.packages
            if type(pkgs) == "string" then pkgs = { pkgs } end
            if type(pkgs) ~= "table" or #pkgs == 0 then pkgs = { "." } end
            local extra = {}
            for _, a in ipairs(o.args or {}) do extra[#extra + 1] = tostring(a) end
            local isDebug = o.build_type and tostring(o.build_type):lower() == "debug"

            if buildmode == "c-archive" or buildmode == "c-shared" then
                fs.mkdirs(libdir)
                fs.mkdirs(incdir)
                local libname = o.libname or o.name or "golib"
                local ext = (buildmode == "c-shared") and (prof.shared_ext or ".so") or ".a"
                local outLib = util.join(libdir, "lib" .. libname .. ext)
                local cmd = { goBin, "build", "-buildmode=" .. buildmode, "-o", outLib }
                for _, a in ipairs(extra) do cmd[#cmd + 1] = a end
                for _, p in ipairs(pkgs) do cmd[#cmd + 1] = tostring(p) end
                exec(cmd, { cwd = src, log = o.log, env = env })
                local genHdr = util.join(libdir, "lib" .. libname .. ".h")
                if fs.isfile(genHdr) then
                    fs.rename(genHdr, util.join(incdir, libname .. ".h"))
                end
                return { includes = { incdir }, libdirs = { libdir }, binaries = { bindir } }
            end

            for _, pkg in ipairs(pkgs) do
                local outTarget = (o.output and #pkgs == 1) and util.join(bindir, o.output) or bindir
                local cmd = { goBin, "build", "-o", outTarget }
                if not isDebug and o.strip ~= false then cmd[#cmd + 1] = "-trimpath" end
                for _, a in ipairs(extra) do cmd[#cmd + 1] = a end
                cmd[#cmd + 1] = tostring(pkg)
                exec(cmd, { cwd = src, log = o.log, env = env })
            end
            return { includes = {}, libdirs = {}, binaries = { bindir } }
        end

        local function run_recipe(spec, ctx, h)
            local opt = ctx.options or {}
            local mopts = ctx.manifest_options or {}
            local cfg = spec.go or {}
            local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
            local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args or {}, mopts.override_args or {})
            return all({
                name = spec.name,
                src = srcDir,
                build_dir = ctx.build_dir,
                prefix = ctx.prefix,
                exec = ctx.exec,
                log = ctx.log,
                env = ctx.env,
                args = h.apply_args(rawArgs, opt),
                build_type = h.build_type,
                go = cfg.go,
                packages = cfg.packages,
                output = cfg.output,
                buildmode = cfg.buildmode,
                libname = cfg.libname,
                cgo = cfg.cgo,
                host_facts = ctx.host_facts,
                profile = ctx.target_facts and tc.target_profile(ctx.target_facts) or nil,
                allow_network_build = opt.allow_network_build or ctx.allow_network_build,
            })
        end

        local api = {
            name = "go",
            priority = 60,
            markers = { "go.mod" },
            resolve_go = resolve_go,
            all = all,
            run_recipe = run_recipe,
        }
        return {
            api = api,
            services = {
                build_systems = {
                    go = { name = "go", impl = api, priority = 60 },
                },
            },
        }
    end,
}
