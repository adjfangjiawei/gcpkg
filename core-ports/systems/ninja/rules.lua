-- Ninja direct build-system plugin (`systems/ninja`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

local M = {}

function M.all(o)
    local exec = o.exec or gcpkg.exec
    local cwd = o.cwd or o.build_dir or o.src
    local jobs = tostring(o.jobs or gcpkg.sys.nproc())
    exec({ o.ninja or "ninja", "-C", cwd, "-j", jobs }, { cwd = cwd, log = o.log, env = o.env })
    return {}
end

function M.run_inner(ctx, opts, compdb, h)
    local files = ctx.inject.files
    local build = util.abs(opts.build_dir or ctx.build_dir or files.build_dir)
    h.exec(ctx, { "ninja", "-C", ctx.project_dir, "-j", "@jobs@" }, opts)
    local out, code = ctx.capture({ "ninja", "-C", ctx.project_dir, "-t", "compdb" }, { env = ctx.env })
    if code == 0 and out and out ~= "" then
        fs.mkdirs(build)
        fs.write(util.join(build, "compile_commands.json"), out)
    end
    h.collect_compdb(ctx, opts, compdb)
end

return M
