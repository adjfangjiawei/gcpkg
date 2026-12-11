-- Direct C/C++ compilation DSL for projects (and simple libraries).
-- Every compile command is recorded before it runs, so the project's own
-- translation units appear in compile_commands.json alongside dependencies.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local toolchain = require("gcpkg.toolchain")
local M = {}

local function flags(o)
    local out = {}
    for _, f in ipairs(o.flags or {}) do
        out[#out + 1] = tostring(f)
    end
    for _, d in ipairs(o.defines or {}) do
        out[#out + 1] = "-D" .. d
    end
    for _, i in ipairs(o.includes or {}) do
        out[#out + 1] = "-I" .. i
    end
    return out
end

function M.compile(o)
    local exec = o.exec or gcpkg.exec
    local record = o.record or function() end
    local cwd = util.abs(o.cwd or fs.cwd())
    local outdir = util.abs(o.outdir or util.join(cwd, ".gcpkg", "build", "obj"), cwd)
    fs.mkdirs(outdir)
    local compiler = o.compiler or gcpkg.sys.compiler(o.cxx and "cxx" or "cc")
    local tail = flags(o)
    local objects = {}
    for _, src in ipairs(o.sources or {}) do
        local absSrc = util.abs(src, cwd)
        local obj = util.join(outdir, util.stem(absSrc) .. ".o")
        local cmd = { compiler }
        for _, f in ipairs(toolchain.flags()) do cmd[#cmd + 1] = f end
        if o.cxx then
            for _, f in ipairs(toolchain.cxx_abi_flags()) do
                local dup = false
                for _, tf in ipairs(tail) do if tf == f then dup = true; break end end
                if not dup then cmd[#cmd + 1] = f end
            end
        end
        cmd[#cmd + 1] = "-c"
        cmd[#cmd + 1] = absSrc
        cmd[#cmd + 1] = "-o"
        cmd[#cmd + 1] = obj
        for _, a in ipairs(tail) do
            cmd[#cmd + 1] = a
        end
        record({ directory = cwd, file = absSrc, arguments = cmd, output = obj,
                 tag = o.tag or "project" })
        exec(cmd, { cwd = cwd, log = o.log })
        objects[#objects + 1] = obj
    end
    return objects
end

function M.link(o)
    local exec = o.exec or gcpkg.exec
    local cwd = util.abs(o.cwd or fs.cwd())
    local compiler = o.compiler or gcpkg.sys.compiler(o.cxx and "cxx" or "cc")
    local cmd = { compiler }
    for _, f in ipairs(toolchain.flags()) do cmd[#cmd + 1] = f end
    if o.cxx then
        for _, f in ipairs(toolchain.abi_link_flags()) do
            local dup = false
            for _, tf in ipairs(o.flags or {}) do if tf == f then dup = true; break end end
            if not dup then cmd[#cmd + 1] = f end
        end
    end
    local hasFuseLd = false
    for _, f in ipairs(o.flags or {}) do
        if tostring(f):find("-fuse-ld=", 1, true) then hasFuseLd = true; break end
    end
    if not hasFuseLd then
        for _, f in ipairs(toolchain.linker_flags()) do cmd[#cmd + 1] = f end
    end
    for _, obj in ipairs(o.objects or {}) do
        cmd[#cmd + 1] = obj
    end
    cmd[#cmd + 1] = "-o"
    cmd[#cmd + 1] = util.abs(o.output, cwd)
    for _, d in ipairs(o.libdirs or {}) do
        cmd[#cmd + 1] = "-L" .. d
        cmd[#cmd + 1] = "-Wl,-rpath," .. d
    end
    for _, f in ipairs(o.flags or {}) do
        cmd[#cmd + 1] = tostring(f)
    end
    for _, lib in ipairs(o.libs or {}) do
        cmd[#cmd + 1] = "-l" .. lib
    end
    for _, lf in ipairs(o.link_flags or {}) do
        cmd[#cmd + 1] = tostring(lf)
    end
    fs.mkdirs(util.dirname(util.abs(o.output, cwd)))
    exec(cmd, { cwd = cwd, log = o.log })
    return util.abs(o.output, cwd)
end

function M.executable(o)
    o.sources = o.sources or {}
    o.outdir = o.outdir or util.join(o.build_dir or fs.cwd(), "obj")
    local objects = M.compile(o)
    return M.link(util.merge(o, { objects = objects }))
end

return M
