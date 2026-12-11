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
