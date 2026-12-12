-- Ninja direct build-system plugin (`systems/ninja`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

local M = {}

function M.all(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local cwd = assert(o.cwd or o.build_dir or o.src, "ninja.all: missing cwd/build_dir/src")
    local jobs = tostring(o.jobs or gcpkg.sys.nproc())
    local ninja = o.ninja or "ninja"
    local cmd = { ninja, "-C", cwd, "-j", jobs }
    for _, a in ipairs(o.args or {}) do cmd[#cmd + 1] = tostring(a) end
    for _, t in ipairs(o.targets or {}) do cmd[#cmd + 1] = tostring(t) end
    exec(cmd, { cwd = cwd, log = o.log, env = o.env })
    local compdbFiles = {}
    local compdbPath = util.join(cwd, "compile_commands.json")
    if o.export_compdb ~= false and not fs.isfile(compdbPath) and o.capture then
        local out, code = o.capture({ ninja, "-C", cwd, "-t", "compdb" }, { env = o.env })
        if code == 0 and type(out) == "string" and out ~= "" then
            fs.write(compdbPath, out)
            compdbFiles[#compdbFiles + 1] = compdbPath
        end
    elseif fs.isfile(compdbPath) then
        compdbFiles[#compdbFiles + 1] = compdbPath
    end
    return { compdb_files = compdbFiles }
end

function M.run_inner(ctx, opts, compdb, h)
    opts = opts or {}
    local files = (ctx and ctx.inject and ctx.inject.files) or {}
    local build = util.abs(opts.build_dir or ctx.build_dir or files.build_dir or ctx.project_dir)
    h.exec(ctx, { "ninja", "-C", ctx.project_dir, "-j", "@jobs@" }, opts)
    local capFn = ctx.capture or require("gcpkg.exec").capture
    local out, code = capFn({ "ninja", "-C", ctx.project_dir, "-t", "compdb" }, { env = ctx.env })
    if code == 0 and type(out) == "string" and out ~= "" then
        fs.mkdirs(build)
        fs.write(util.join(build, "compile_commands.json"), out)
    end
    h.collect_compdb(ctx, opts, compdb)
end

return M
