-- Cargo adapter. rustc cannot be indexed by compile_commands.json (use
-- rust-analyzer for Rust navigation), but the crate is still built unmodified
-- and its artifacts are installed into the port prefix, so C/C++ dependents
-- can link the resulting static library through ordinary -L/-l flags.
--
-- `cargo` is expected on PATH: the `rust` tool port exports its toolchain
-- bin/ directory and port.dependency_env() prepends it for dependents.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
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
    local pathEnv = (env and env.PATH) or os.getenv("PATH") or ""
    for dir in tostring(pathEnv):gmatch("[^:]+") do
        local rustcBin = util.join(dir, "rustc")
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
    local osName = gcpkg and gcpkg.sys and gcpkg.sys.os and tostring(gcpkg.sys.os()):lower() or "linux"
    if osName == "darwin" or osName == "macos" or osName == "windows" then
        return
    end
    local lld = resolve_rust_lld(env)
    if not lld then return end
    local driver = resolve_linker_driver(env)

    local extra = {}
    local existing = env.CARGO_ENCODED_RUSTFLAGS or env.RUSTFLAGS or os.getenv("RUSTFLAGS") or ""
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
    local exec = o.exec or gcpkg.exec
    local isDebug = o.build_type and tostring(o.build_type):lower() == "debug"
    local buildDir = o.build_dir or o.src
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
    for _, f in ipairs(o.args or {}) do
        cmd[#cmd + 1] = tostring(f)
    end
    exec(cmd, { cwd = o.src, log = o.log, env = env })

    local target = util.join(targetDir, isDebug and "debug" or "release")
    if not o.prefix then
        return { libdirs = { target }, binaries = { target } }
    end
    local libdir = util.join(o.prefix, "lib")
    local bindir = util.join(o.prefix, "bin")
    fs.mkdirs(libdir)
    fs.mkdirs(bindir)
    for _, name in ipairs(fs.listdir(target) or {}) do
        local src = util.join(target, name)
        if fs.isfile(src) then
            local dest
            if name:match("%.a$") or name:match("%.so") or name:match("%.rlib$") then
                dest = util.join(libdir, name)
            elseif not name:match("%.") and not name:match("%.d$") then
                dest = util.join(bindir, name)
            end
            if dest then
                exec({ "cp", "-a", src, dest }, { log = o.log, env = o.env })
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
