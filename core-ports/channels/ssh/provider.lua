-- SSH remote store transfer provider (`core-ports/channels/ssh/provider.lua`).
local exec = require("gcpkg.exec")
local tools = require("gcpkg.tools")

local M = { name = "ssh", scheme = "ssh", priority = 100 }

local function shquote(s)
    return "'" .. tostring(s or ""):gsub("'", "'\\''") .. "'"
end

function M.available()
    return exec.have("ssh")
end

function M.parse_target(raw)
    local s = tostring(raw or "")
    local userHost, port, path = s:match("^ssh://([^/:]+):(%d+)(/.*)$")
    if userHost then
        return { kind = "remote", scheme = "ssh", host = userHost, port = port, path = path, raw = s }
    end
    userHost, path = s:match("^ssh://([^/]+)(/.*)$")
    if userHost then
        return { kind = "remote", scheme = "ssh", host = userHost, path = path, raw = s }
    end
    local user, host, p = s:match("^([^@/:]+@[^:/]+):(/.+)$")
    if user and p then
        return { kind = "remote", scheme = "ssh", host = user, path = p, raw = s }
    end
    return nil
end

local function ssh_cmd(target, opts)
    local parts = { "ssh", "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=accept-new" }
    if target.port then
        parts[#parts + 1] = "-p"
        parts[#parts + 1] = tostring(target.port)
    end
    if opts and opts.ssh_key then
        parts[#parts + 1] = "-i"
        parts[#parts + 1] = shquote(opts.ssh_key)
    end
    parts[#parts + 1] = shquote(target.host)
    return table.concat(parts, " ")
end

function M.pull(srcTarget, dstRoot, opts)
    local tarBin = tools.resolve("tar", dstRoot)
    local remoteCmd = "cd " .. shquote(srcTarget.path) ..
        " && dirs=''; for d in pkg manifest compdb bin lib; do [ -e \"$d\" ] && dirs=\"$dirs $d\"; done;" ..
        " [ -n \"$dirs\" ] && tar -cf - $dirs"
    local pipeline = ssh_cmd(srcTarget, opts) .. " " .. shquote(remoteCmd) ..
        " | " .. shquote(tarBin) .. " -xf - -C " .. shquote(dstRoot)
    exec.run({ "bash", "-c", pipeline }, { env = tools.env(dstRoot), toolchain = false })
end

function M.push(stageDir, dstTarget, srcRoot, opts)
    local tarBin = tools.resolve("tar", srcRoot)
    local remoteCmd = "mkdir -p " .. shquote(dstTarget.path) .. " && tar -xf - -C " .. shquote(dstTarget.path)
    local pipeline = shquote(tarBin) .. " -cf - -C " .. shquote(stageDir) .. " ." ..
        " | " .. ssh_cmd(dstTarget, opts) .. " " .. shquote(remoteCmd)
    exec.run({ "bash", "-c", pipeline }, { env = tools.env(srcRoot), toolchain = false })
end

return M
