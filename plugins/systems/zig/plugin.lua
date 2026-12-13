-- Zig Build-System Plugin (Boundaries #8, #61).
-- Resolves `zig` strictly from `ports/zig--ziglang`, isolates all Zig caches inside `buildDir`,
-- and derives `-Dtarget=` from orthogonal `c-toolchain` profile.
local util = require("gcpkg.util")

local OPT_MAP = {
    debug = "Debug",
    minsizerel = "ReleaseSmall",
    relwithdebinfo = "ReleaseSafe",
    release = "ReleaseFast",
}

local function zig_target_of(prof, opts)
    local arch = prof.arch or "x86_64"
    local osName = (prof.os == "macos") and "macos" or (prof.os or "linux")
    local abiName = (prof.libc == "musl") and "musl"
        or (prof.libc == "bionic" and "android")
        or (prof.os == "windows" and (prof.libc == "msvcrt" and "gnu" or "msvc"))
        or (prof.os == "linux" and "gnu")
        or "none"
    local t = arch .. "-" .. osName .. "-" .. abiName
    if opts and opts.libc_version and opts.libc_version ~= "" and abiName == "gnu" then
        t = t .. "." .. tostring(opts.libc_version)
    end
    return t
end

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

        local function resolve_zig(o)
            if o and type(o.zig) == "string" and o.zig ~= "" then return o.zig end
            local bin = find_dep_bin(fs, scope:dep("ports/zig--ziglang"), isWin and { "zig.exe", "zig" } or { "zig" })
            if bin then return bin end
            error("E_HOST_TOOL_FORBIDDEN: zig binary not found in installed ports/zig--ziglang")
        end

        local function all(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local src = assert(o.src, "zig.all: missing src")
            local prefix = assert(o.prefix, "zig.all: missing prefix")
            local buildDir = o.build_dir or util.join(src, ".zig-build")
            local cacheDir = util.join(buildDir, "zig-cache")
            local globalCache = util.join(buildDir, "zig-global-cache")
            fs.mkdirs(prefix)
            fs.mkdirs(cacheDir)
            fs.mkdirs(globalCache)

            local cmd = {
                resolve_zig(o), "build",
                "--prefix", prefix,
                "--cache-dir", cacheDir,
                "--global-cache-dir", globalCache,
            }
            if o.system_pkg_dir and fs.isdir(o.system_pkg_dir) then
                cmd[#cmd + 1] = "--system"
                cmd[#cmd + 1] = o.system_pkg_dir
            end
            if o.jobs and tonumber(o.jobs) then
                cmd[#cmd + 1] = "-j" .. tostring(math.max(1, math.floor(tonumber(o.jobs))))
            end
            local hasOpt, hasTarget = false, false
            for _, a in ipairs(o.args or {}) do
                local s = tostring(a)
                if s:match("^%-Doptimize=") or s:match("^%-Drelease") then hasOpt = true end
                if s:match("^%-Dtarget=") then hasTarget = true end
                cmd[#cmd + 1] = s
            end
            local prof = o.profile or tc.target_profile(o)
            if not hasTarget and tc.is_cross(prof, o.host_facts) then
                cmd[#cmd + 1] = "-Dtarget=" .. zig_target_of(prof, o)
            end
            if not hasOpt and o.optimize ~= false then
                local bt = tostring(o.build_type or "release"):lower()
                cmd[#cmd + 1] = "-Doptimize=" .. (OPT_MAP[bt] or "ReleaseFast")
            end
            if o.step and tostring(o.step) ~= "" then
                cmd[#cmd + 1] = tostring(o.step)
            end

            exec(cmd, { cwd = src, log = o.log, env = o.env })
            return {
                includes = { util.join(prefix, "include") },
                libdirs = { util.join(prefix, "lib") },
                binaries = { util.join(prefix, "bin") },
            }
        end

        local function run_recipe(spec, ctx, h)
            local opt = ctx.options or {}
            local mopts = ctx.manifest_options or {}
            local cfg = spec.zig or {}
            local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
            local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args or {}, mopts.override_args or {})
            return all({
                src = srcDir,
                build_dir = ctx.build_dir,
                prefix = ctx.prefix,
                exec = ctx.exec,
                log = ctx.log,
                jobs = opt.jobs or cfg.jobs or ctx.jobs,
                env = ctx.env,
                args = h.apply_args(rawArgs, opt),
                build_type = h.build_type,
                zig = cfg.zig,
                step = cfg.step,
                optimize = cfg.optimize,
                host_facts = ctx.host_facts,
                profile = ctx.target_facts and tc.target_profile(ctx.target_facts) or nil,
            })
        end

        local api = {
            name = "zig",
            priority = 50,
            markers = { "build.zig" },
            resolve_zig = resolve_zig,
            all = all,
            run_recipe = run_recipe,
        }
        return {
            api = api,
            services = {
                build_systems = {
                    zig = { name = "zig", impl = api, priority = 50 },
                },
            },
        }
    end,
}
