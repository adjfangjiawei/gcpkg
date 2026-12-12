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

local function sh_quote(s)
    s = tostring(s)
    if s:match("^[%w%._/%-%+=:,@]+$") then return s end
    return "'" .. s:gsub("'", "'\\''") .. "'"
end

local function ninja_escape_path(s)
    return tostring(s):gsub("%$", "$$"):gsub(":", "$:"):gsub(" ", "$ ")
end

local function ninja_escape_cmd(s)
    return tostring(s):gsub("%$", "$$")
end

local function quote_cmd(cmd)
    local parts = {}
    for i, a in ipairs(cmd) do
        parts[i] = sh_quote(a)
    end
    return table.concat(parts, " ")
end

function M.compile(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local record = o.record or function() end
    local cwd = util.abs(o.cwd or fs.cwd())
    local outdir = util.abs(o.outdir or util.join(cwd, ".gcpkg", "build", "obj"), cwd)
    fs.mkdirs(outdir)
    local compiler = o.compiler or gcpkg.sys.compiler(o.cxx and "cxx" or "cc")
    local tail = flags(o)
    local objects = {}
    local jobsList = {}
    local seenStem = {}

    for idx, src in ipairs(o.sources or {}) do
        local absSrc = util.abs(src, cwd)
        local stem = util.stem(absSrc)
        local objName
        if not seenStem[stem] then
            seenStem[stem] = true
            objName = stem .. ".o"
        else
            objName = string.format("%s_%d.o", stem, idx)
        end
        local obj = util.join(outdir, objName)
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
        objects[#objects + 1] = obj
        jobsList[#jobsList + 1] = { src = absSrc, obj = obj, cmd = cmd }
    end

    local maxJobs = tonumber(o.jobs) or (gcpkg.sys.nproc and gcpkg.sys.nproc()) or 1
    -- Native C++ multi-threaded compilation when multiple translation units exist.
    if #jobsList >= 2 and maxJobs > 1 and not o.exec and gcpkg.sys.parallel_exec then
        local tasks = {}
        for i, j in ipairs(jobsList) do
            tasks[i] = { cmd = j.cmd, cwd = cwd, env = o.env, log = o.log }
        end
        local results = gcpkg.sys.parallel_exec(tasks, { jobs = maxJobs, fail_fast = true })
        for i, r in ipairs(results) do
            if r.ran and r.code ~= 0 then
                error("cc.compile failed (exit " .. tostring(r.code) .. "): " ..
                      table.concat(jobsList[i].cmd, " "))
            end
        end
        return objects
    end
    if #jobsList >= 4 and maxJobs > 1 and gcpkg.sys.os() ~= "windows" then
        if gcpkg.have("ninja") then
            local lines = {
                "rule cc",
                "  command = $cmd",
                "  description = CC $out",
                "",
            }
            for _, j in ipairs(jobsList) do
                lines[#lines + 1] = "build " .. ninja_escape_path(j.obj) .. ": cc " .. ninja_escape_path(j.src)
                lines[#lines + 1] = "  cmd = " .. ninja_escape_cmd(quote_cmd(j.cmd))
            end
            local ninjaFile = util.join(outdir, "_cc_build.ninja")
            fs.write(ninjaFile, table.concat(lines, "\n") .. "\n")
            exec({ "ninja", "-f", ninjaFile, "-j", tostring(maxJobs) }, { cwd = cwd, env = o.env, log = o.log })
            return objects
        elseif gcpkg.sys.os() ~= "windows" and gcpkg.have("xargs") then
            local nulItems = {}
            for _, j in ipairs(jobsList) do
                nulItems[#nulItems + 1] = quote_cmd(j.cmd)
            end
            local nulFile = util.join(outdir, "_cc_jobs.nul")
            fs.write(nulFile, table.concat(nulItems, "\0") .. "\0")
            exec({ "sh", "-c", "xargs -0 -P " .. tostring(maxJobs) .. " -n 1 sh -c 'eval \"$1\"' _ < " .. sh_quote(nulFile) },
                 { cwd = cwd, env = o.env, log = o.log })
            return objects
        end
    end

    for _, j in ipairs(jobsList) do
        exec(j.cmd, { cwd = cwd, env = o.env, log = o.log })
    end
    return objects
end

function M.link(o)
    o = o or {}
    local exec = o.exec or gcpkg.exec
    local cwd = util.abs(o.cwd or fs.cwd())
    local compiler = o.compiler or gcpkg.sys.compiler(o.cxx and "cxx" or "cc")
    local tgtOs = toolchain.target_os and toolchain.target_os() or gcpkg.sys.os()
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
    for _, list in ipairs({ o.flags or {}, o.link_flags or {} }) do
        for _, f in ipairs(list) do
            if tostring(f):find("-fuse-ld=", 1, true) then hasFuseLd = true; break end
        end
        if hasFuseLd then break end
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
        if tgtOs ~= "windows" then
            cmd[#cmd + 1] = "-Wl,-rpath," .. d
        end
    end
    for _, f in ipairs(o.flags or {}) do
        cmd[#cmd + 1] = tostring(f)
    end
    for _, lib in ipairs(o.libs or {}) do
        local s = tostring(lib)
        if s:sub(1, 1) == "-" or s:sub(1, 1) == "/" or s:match("%.a$") or s:match("%.so") or s:match("%.dylib$") or s:match("%.lib$") then
            cmd[#cmd + 1] = s
        else
            cmd[#cmd + 1] = "-l" .. s
        end
    end
    for _, lf in ipairs(o.link_flags or {}) do
        cmd[#cmd + 1] = tostring(lf)
    end
    fs.mkdirs(util.dirname(util.abs(o.output, cwd)))
    exec(cmd, { cwd = cwd, env = o.env, log = o.log })
    return util.abs(o.output, cwd)
end

function M.executable(o)
    o = o or {}
    o.sources = o.sources or {}
    o.outdir = o.outdir or util.join(o.build_dir or fs.cwd(), "obj")
    local objects = M.compile(o)
    return M.link(util.merge(o, { objects = objects }))
end

function M.all(o)
    o = o or {}
    if o.output then
        local bin = M.executable(o)
        return { binaries = { util.dirname(bin) } }
    end
    M.compile(o)
    return {}
end

return M
