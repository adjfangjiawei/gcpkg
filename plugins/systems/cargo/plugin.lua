-- Cargo/Rust Build-System Plugin (Boundary #61: Hermetic Offline Default + Explicit Toolchain Dep).
-- Resolves `cargo`/`rustc` strictly from `ports/rust--rust-lang` and configures LLD via `c-toolchain`.
-- Enforces `--offline` (and `--frozen` when Cargo.lock exists) + `CARGO_NET_OFFLINE=true` unless
-- `o.allow_network_build == true`.
local util = require("gcpkg.util")

local LIB_PATS = { "%.a$", "%.so$", "%.so%.[%d%.]+$", "%.dylib$", "%.lib$", "%.rlib$" }
local BIN_PATS = { "%.dll$", "%.exe$" }
local SKIP_PATS = { "%.d$", "%.rmeta$", "%.pdb$" }

local function matches_any(name, pats)
    for _, pat in ipairs(pats) do
        if name:match(pat) then return true end
    end
    return false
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

        local function resolve_cargo(o)
            if o and type(o.cargo) == "string" and o.cargo ~= "" then return o.cargo end
            local bin = find_dep_bin(fs, scope:dep("ports/rust--rust-lang"), isWin and { "cargo.exe", "cargo" } or { "cargo" })
            if bin then return bin end
            error("E_HOST_TOOL_FORBIDDEN: cargo binary not found in installed ports/rust--rust-lang")
        end

        local function apply_linker_rustflags(env, prof)
            if prof.os == "macos" or prof.os == "windows" then return end
            local driver = (env and env.GCPKG_CC_REAL) or tc.compiler("cc")
            local lld = tc.linker()
            local extra = {}
            local existing = env.CARGO_ENCODED_RUSTFLAGS or env.RUSTFLAGS or ""
            if driver and driver ~= "" and not existing:find("linker=", 1, true) then
                extra[#extra + 1] = "-C"
                extra[#extra + 1] = "linker=" .. driver
            end
            if lld and lld ~= "" and lld:lower():find("lld", 1, true) and not existing:find("-fuse-ld=", 1, true) then
                extra[#extra + 1] = "-C"
                extra[#extra + 1] = "link-arg=-fuse-ld=" .. lld
            end
            if #extra == 0 then return end
            if env.CARGO_ENCODED_RUSTFLAGS and env.CARGO_ENCODED_RUSTFLAGS ~= "" then
                env.CARGO_ENCODED_RUSTFLAGS = env.CARGO_ENCODED_RUSTFLAGS .. "\x1f" .. table.concat(extra, "\x1f")
            else
                local add = table.concat(extra, " ")
                env.RUSTFLAGS = (existing ~= "" and (existing .. " " .. add) or add)
            end
            if driver and (not env.CARGO_HOST_LINKER or env.CARGO_HOST_LINKER == "") then
                env.CARGO_HOST_LINKER = driver
            end
        end

        local function all(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local src = assert(o.src, "cargo.all: missing src")
            local isDebug = o.build_type and tostring(o.build_type):lower() == "debug"
            local buildDir = o.build_dir or src
            local targetDir = util.join(buildDir, "target")
            local cargoHome = util.join(buildDir, ".cargo-home")
            fs.mkdirs(targetDir)
            fs.mkdirs(cargoHome)

            local prof = o.profile or tc.target_profile(o)
            local env = util.merge(o.env or {}, {
                CARGO_TARGET_DIR = targetDir,
                CARGO_HOME = (o.env and o.env.CARGO_HOME and o.env.CARGO_HOME ~= "") and o.env.CARGO_HOME or cargoHome,
            })
            if o.allow_network_build ~= true then
                env.CARGO_NET_OFFLINE = "true"
            end
            apply_linker_rustflags(env, prof)

            local cmd = { resolve_cargo(o), "build" }
            if not isDebug then cmd[#cmd + 1] = "--release" end
            if o.allow_network_build ~= true then
                cmd[#cmd + 1] = "--offline"
                if fs.isfile(util.join(src, "Cargo.lock")) then
                    cmd[#cmd + 1] = "--frozen"
                end
            end
            local cargoTriple = env.CARGO_BUILD_TARGET
            for idx, f in ipairs(o.args or {}) do
                local s = tostring(f)
                if s == "--target" and o.args[idx + 1] then cargoTriple = tostring(o.args[idx + 1])
                elseif s:match("^%-%-target=(.+)$") then cargoTriple = s:match("^%-%-target=(.+)$") end
                cmd[#cmd + 1] = s
            end
            exec(cmd, { cwd = src, log = o.log, env = env })

            local profileName = isDebug and "debug" or "release"
            local target = (cargoTriple and cargoTriple ~= "")
                and util.join(targetDir, cargoTriple, profileName)
                or util.join(targetDir, profileName)
            if not fs.isdir(target) then target = util.join(targetDir, profileName) end
            if not o.prefix then return { libdirs = { target }, binaries = { target } } end

            local libdir = util.join(o.prefix, "lib")
            local bindir = util.join(o.prefix, "bin")
            fs.mkdirs(libdir)
            fs.mkdirs(bindir)
            for _, name in ipairs(fs.listdir(target) or {}) do
                local p = util.join(target, name)
                if fs.isfile(p) then
                    local dest
                    if matches_any(name, LIB_PATS) then
                        dest = util.join(libdir, name)
                    elseif matches_any(name, BIN_PATS) then
                        dest = util.join(bindir, name)
                    elseif prof.os ~= "windows" and not matches_any(name, SKIP_PATS) then
                        local head = fs.read_head(p, 4) or ""
                        if head == "\127ELF" or head == "\207\250\237\254" or head == "\206\250\237\254" then
                            dest = util.join(bindir, name)
                        end
                    end
                    if dest then
                        fs.copy(p, dest)
                        if prof.os ~= "windows" and dest:sub(1, #bindir) == bindir then
                            pcall(fs.chmod, dest, 493)
                        end
                    end
                end
            end
            return { libdirs = { libdir }, binaries = { bindir } }
        end

        local function run_recipe(spec, ctx, h)
            local opt = ctx.options or {}
            local mopts = ctx.manifest_options or {}
            local cfg = spec.cargo or {}
            local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
            local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args or {}, mopts.override_args or {})
            return all({
                src = srcDir,
                build_dir = ctx.build_dir,
                prefix = ctx.prefix,
                exec = ctx.exec,
                log = ctx.log,
                env = ctx.env,
                args = h.apply_args(rawArgs, opt),
                build_type = h.build_type,
                allow_network_build = opt.allow_network_build or ctx.allow_network_build,
                profile = ctx.target_facts and tc.target_profile(ctx.target_facts) or nil,
            })
        end

        local api = {
            name = "cargo",
            priority = 40,
            markers = { "Cargo.toml" },
            resolve_cargo = resolve_cargo,
            all = all,
            run_recipe = run_recipe,
        }
        return {
            api = api,
            services = {
                build_systems = {
                    cargo = { name = "cargo", impl = api, priority = 40 },
                },
            },
        }
    end,
}
