-- Cargo adapter. rustc cannot be indexed by compile_commands.json (use
-- rust-analyzer for Rust navigation), but the crate is still built unmodified
-- and its artifacts are installed into the port prefix, so C/C++ dependents
-- can link the resulting static library through ordinary -L/-l flags.
--
-- `cargo` is expected on PATH: the `toolchains/rust--rust-lang` tool port exports
-- its toolchain bin/ directory and port.dependency_env() prepends it for dependents.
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

-- Resolve an LLD binary for rustc/cargo on ELF targets so rustc never falls
-- back to GNU BFD `ld` when linking target binaries, proc-macros, or build.rs.
-- Priority:
--   1. Active gcpkg toolchain linker (`GCPKG_LINKER` / `toolchain.linker()`, e.g. ld.lld)
--   2. Bundled `gcc-ld/ld.lld` or `rust-lld` shipped inside the store `rustc` prefix
local function resolve_rust_lld(env)
    local cand = env and env.GCPKG_LINKER
    if type(cand) == "string" and cand ~= "" and cand:lower():find("lld", 1, true) and fs.isfile(cand) then
        return cand
    end
    local okTc, tc = pcall(require, "gcpkg.toolchain")
    if okTc and tc and type(tc.linker) == "function" then
        local okLd, ld = pcall(tc.linker)
        if okLd and type(ld) == "string" and ld ~= "" and ld:lower():find("lld", 1, true) and fs.isfile(ld) then
            return ld
        end
    end
    -- Fallback: locate rustc on PATH and check its bundled gcc-ld/ld.lld or rust-lld
    local isWin = (gcpkg.sys.os() == "windows")
    local pathEnv = (env and env.PATH) or gcpkg.sys.getenv("PATH") or ""
    local sepPat = isWin and "[^;]+" or "[^:]+"
    local rustcName = isWin and "rustc.exe" or "rustc"
    for dir in tostring(pathEnv):gmatch(sepPat) do
        local rustcBin = util.join(dir, rustcName)
        if fs.isfile(rustcBin) then
            local rustPrefix = util.dirname(dir)
            local rustlib = util.join(rustPrefix, "lib", "rustlib")
            if fs.isdir(rustlib) then
                for _, entry in ipairs(fs.listdir(rustlib) or {}) do
                    local gld = util.join(rustlib, entry, "bin", "gcc-ld", "ld.lld")
                    if fs.isfile(gld) then return gld end
                    local rlld = util.join(rustlib, entry, "bin", "rust-lld")
                    if fs.isfile(rlld) then return rlld end
                end
            end
        end
    end
    return nil
end

local function resolve_linker_driver(env)
    if env and type(env.GCPKG_CC_REAL) == "string" and env.GCPKG_CC_REAL ~= "" and fs.isfile(env.GCPKG_CC_REAL) then
        return env.GCPKG_CC_REAL
    end
    local okTc, tc = pcall(require, "gcpkg.toolchain")
    if okTc and tc and type(tc.compiler) == "function" then
        local okCc, cc = pcall(tc.compiler, "cc")
        if okCc and type(cc) == "string" and cc ~= "" and fs.isfile(cc) then
            return cc
        end
    end
    if env and type(env.CC) == "string" and env.CC ~= "" and fs.isfile(env.CC) then
        return env.CC
    end
    return nil
end

local function apply_lld_rustflags(env)
    local tgtOs = (toolchain.target_os and toolchain.target_os()) or (gcpkg and gcpkg.sys and gcpkg.sys.os and gcpkg.sys.os()) or "linux"
    tgtOs = tostring(tgtOs):lower()
    if tgtOs == "darwin" or tgtOs == "macos" or tgtOs == "windows" then
        return
    end
    local lld = resolve_rust_lld(env)
    if not lld then return end
    local driver = resolve_linker_driver(env)

    local extra = {}
    local existing = env.CARGO_ENCODED_RUSTFLAGS or env.RUSTFLAGS or gcpkg.sys.getenv("RUSTFLAGS") or ""
    if driver and not existing:find("linker=", 1, true) then
        extra[#extra + 1] = "-C"
        extra[#extra + 1] = "linker=" .. driver
    end
    if not existing:find("-fuse-ld=", 1, true) then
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

function M.all(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local src = assert(o.src, "cargo.all: missing src")
    local isDebug = o.build_type and tostring(o.build_type):lower() == "debug"
    local buildDir = o.build_dir or src
    local targetDir = util.join(buildDir, "target")
    local cargoHome = util.join(buildDir, ".cargo-home")
    fs.mkdirs(targetDir)
    fs.mkdirs(cargoHome)
    local env = util.merge(o.env or {}, {
        CARGO_TARGET_DIR = targetDir,
        CARGO_HOME = (o.env and o.env.CARGO_HOME and o.env.CARGO_HOME ~= "") and o.env.CARGO_HOME or cargoHome,
    })
    apply_lld_rustflags(env)
    local cmd = { "cargo", "build" }
    if not isDebug then
        cmd[#cmd + 1] = "--release"
    end
    local cargoTriple = env.CARGO_BUILD_TARGET
    for idx, f in ipairs(o.args or {}) do
        local s = tostring(f)
        if s == "--target" and o.args[idx + 1] then
            cargoTriple = tostring(o.args[idx + 1])
        elseif s:match("^%-%-target=(.+)$") then
            cargoTriple = s:match("^%-%-target=(.+)$")
        end
        cmd[#cmd + 1] = s
    end
    exec(cmd, { cwd = src, log = o.log, env = env })

    local profile = isDebug and "debug" or "release"
    local target = (cargoTriple and cargoTriple ~= "")
                   and util.join(targetDir, cargoTriple, profile)
                   or util.join(targetDir, profile)
    if not fs.isdir(target) then
        target = util.join(targetDir, profile)
    end
    if not o.prefix then
        return { libdirs = { target }, binaries = { target } }
    end
    local libdir = util.join(o.prefix, "lib")
    local bindir = util.join(o.prefix, "bin")
    fs.mkdirs(libdir)
    fs.mkdirs(bindir)
    local isWin = (toolchain.target_os and toolchain.target_os() == "windows") or (gcpkg.sys.os() == "windows")
    local bm = bs_meta()
    local function matches_any(name, pats)
        for _, pat in ipairs(pats or {}) do
            if name:match(pat) then return true end
        end
        return false
    end
    for _, name in ipairs(fs.listdir(target) or {}) do
        local p = util.join(target, name)
        if fs.isfile(p) then
            local dest
            if matches_any(name, bm.lib_patterns or { "%.a$", "%.so$", "%.so%.[%d%.]+$", "%.dylib$", "%.lib$", "%.rlib$" }) then
                dest = util.join(libdir, name)
            elseif matches_any(name, bm.bin_patterns or { "%.dll$", "%.exe$" }) then
                dest = util.join(bindir, name)
            elseif not isWin and not matches_any(name, bm.skip_patterns or { "%.d$", "%.rmeta$", "%.pdb$" }) then
                local head = fs.read_head and fs.read_head(p, 4) or nil
                if head and (head:sub(1, 4) == "\127ELF" or head:sub(1, 4) == "\207\250\237\254" or head:sub(1, 4) == "\206\250\237\254") then
                    dest = util.join(bindir, name)
                end
            end
            if dest then
                fs.copy(p, dest)
                if not isWin and dest:sub(1, #bindir) == bindir and fs.chmod then
                    fs.chmod(dest, 493)
                end
            end
        end
    end
    return { libdirs = { libdir }, binaries = { bindir } }
end

-- Recipe plugin entrypoint: invoked generically by the gcpkg microkernel (`recipe.lua`).
function M.run_recipe(spec, ctx, h)
    local opt = ctx.options or {}
    local mopts = ctx.manifest_options or {}
    local cfg = spec.cargo or {}
    local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                   or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
    local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfg.args or {}), h.feature_args, mopts.override_args or {})
    local args = h.options.apply_args(rawArgs, opt)
    return M.all {
        src = srcDir, build_dir = ctx.build_dir,
        prefix = ctx.prefix, exec = ctx.exec, log = ctx.log,
        env = ctx.env, args = args, build_type = h.build_type,
    }
end

return M
