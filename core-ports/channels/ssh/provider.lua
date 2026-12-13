-- SSH remote store transfer & remote ABI probe provider (`core-ports/channels/ssh/provider.lua`).
-- Pure behavior over sibling `features.yaml` (`provider:`).
local exec = require("gcpkg.exec")
local tools = require("gcpkg.tools")
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local PORT_DIR = _G.GCPKG_PORT_DIR or ""
local FMETA = (PORT_DIR ~= "" and yaml.parse_file(util.join(PORT_DIR, "features.yaml"))) or {}
local PMETA = type(FMETA.provider) == "table" and FMETA.provider or {}

local M = {
    name = tostring(PMETA.name or "ssh"),
    scheme = tostring(PMETA.scheme or "ssh"),
    priority = tonumber(PMETA.priority) or 100,
}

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
        return { kind = "remote", scheme = "ssh", host = userHost, port = port, path = path:gsub("/+$", ""), raw = s }
    end
    userHost, path = s:match("^ssh://([^/]+)(/.*)$")
    if userHost then
        return { kind = "remote", scheme = "ssh", host = userHost, path = path:gsub("/+$", ""), raw = s }
    end
    local user, host, p = s:match("^([^@/:]+@[^:/]+):(/.+)$")
    if user and p then
        return { kind = "remote", scheme = "ssh", host = user, path = p:gsub("/+$", ""), raw = s }
    end
    return nil
end

local function ssh_argv(target, opts, remoteCmd)
    local argv = { "ssh" }
    for _, opt in ipairs(PMETA.ssh_options or { "BatchMode=yes", "StrictHostKeyChecking=accept-new" }) do
        argv[#argv + 1] = "-o"
        argv[#argv + 1] = tostring(opt)
    end
    if target.port then argv[#argv + 1] = "-p"; argv[#argv + 1] = tostring(target.port) end
    local keyFile = (opts and opts.ssh_key) or gcpkg.sys.getenv("GCPKG_SSH_KEY")
    if keyFile and keyFile ~= "" then argv[#argv + 1] = "-i"; argv[#argv + 1] = keyFile end
    argv[#argv + 1] = target.host
    argv[#argv + 1] = remoteCmd
    return argv
end

local function ssh_cmd(target, opts)
    local parts = { "ssh" }
    for _, opt in ipairs(PMETA.ssh_options or { "BatchMode=yes", "StrictHostKeyChecking=accept-new" }) do
        parts[#parts + 1] = "-o"
        parts[#parts + 1] = tostring(opt)
    end
    if target.port then parts[#parts + 1] = "-p"; parts[#parts + 1] = tostring(target.port) end
    local keyFile = (opts and opts.ssh_key) or gcpkg.sys.getenv("GCPKG_SSH_KEY")
    if keyFile and keyFile ~= "" then parts[#parts + 1] = "-i"; parts[#parts + 1] = shquote(keyFile) end
    parts[#parts + 1] = shquote(target.host)
    return table.concat(parts, " ")
end

function M.probe_host(target, opts)
    local interps = table.concat(PMETA.remote_interps or {}, " ")
    local probeScript = table.concat({
        'echo "os=$(uname -s | tr A-Z a-z)"',
        'echo "arch=$(uname -m)"',
        'echo "kernel=$(uname -r)"',
        'echo "page_size=$(getconf PAGESIZE 2>/dev/null || echo 4096)"',
        'ldd_out=$(ldd --version 2>&1 | head -n 2 || true)',
        'if echo "$ldd_out" | grep -qi musl; then',
        '  echo "libc=musl"',
        '  echo "libc_version=$(echo "$ldd_out" | grep -oE "[0-9]+\\.[0-9]+(\\.[0-9]+)?" | head -n 1)"',
        'else',
        '  echo "libc=glibc"',
        '  echo "libc_version=$(getconf GNU_LIBC_VERSION 2>/dev/null | awk "{print \\$2}" || echo "$ldd_out" | head -n 1 | grep -oE "[0-9]+\\.[0-9]+(\\.[0-9]+)?" | tail -n 1)"',
        'fi',
        'for i in ' .. interps .. '; do',
        '  if [ -e "$i" ]; then echo "interp=$i"; break; fi',
        'done',
        'if [ -r /proc/cpuinfo ]; then',
        '  flags=$(grep -m1 -E "^(flags|Features)[[:space:]]*:" /proc/cpuinfo | cut -d: -f2-)',
        '  echo "cpu_flags=$flags"',
        'fi',
    }, "; ")
    local out, code = exec.capture(ssh_argv(target, opts, probeScript), { toolchain = false })
    if code ~= 0 or type(out) ~= "string" or out == "" then
        return nil, "remote SSH ABI probe failed (exit " .. tostring(code) .. ")"
    end
    local facts = { schema = 1, remote = target.raw, cpu_flags = {} }
    for line in out:gmatch("[^\r\n]+") do
        local k, v = line:match("^([%w_]+)=(.*)$")
        if k and v then
            v = util.trim(v)
            if k == "page_size" then facts.page_size = tonumber(v) or 4096
            elseif k == "kernel" then facts.kernel_version = v
            elseif k == "cpu_flags" then
                for tok in v:gmatch("%S+") do facts.cpu_flags[tok:lower()] = true end
            elseif v ~= "" then
                facts[k] = v
            end
        end
    end
    local archAliases = PMETA.arch_aliases or {}
    if facts.arch and archAliases[facts.arch] then facts.arch = archAliases[facts.arch] end
    local osDefs = (PMETA.os_defaults or {})[facts.os or ""]
    if type(osDefs) == "table" then
        for k, v in pairs(osDefs) do
            if not facts[k] then facts[k] = v end
        end
    end
    return facts
end

function M.pull(srcTarget, dstRoot, opts)
    local tarBin = tools.resolve("tar", dstRoot)
    local subdirs = table.concat(PMETA.store_subdirs or { "pkg", "manifest", "compdb", "bin", "lib" }, " ")
    local remoteCmd = "cd " .. shquote(srcTarget.path) ..
        " && dirs=''; for d in " .. subdirs .. "; do [ -e \"$d\" ] && dirs=\"$dirs $d\"; done;" ..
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

--- Construct an argv that executes a single executable port (`_run-one`) inside
-- a remote store over SSH, preserving the unified `gcpkg run --store ...` UX.
function M.build_remote_run_cmd(target, childArgs, opts)
    opts = opts or {}
    local remoteBin = opts.remote_bin or gcpkg.sys.getenv("GCPKG_REMOTE_BIN") or ""
    local envPrefix = {}
    for k, v in pairs(opts.env or {}) do
        if type(k) == "string" and k:match("^[%a_][%w_]*$") then
            envPrefix[#envPrefix + 1] = k .. "=" .. shquote(tostring(v))
        end
    end
    table.sort(envPrefix)
    local quotedArgs = {}
    for _, a in ipairs(childArgs or {}) do
        quotedArgs[#quotedArgs + 1] = shquote(tostring(a))
    end
    local findBin
    if remoteBin ~= "" then
        findBin = "GCPKG_BIN=" .. shquote(remoteBin)
    else
        local bundled = target.path .. "/bin/gcpkg"
        findBin = "if [ -x " .. shquote(bundled) .. " ]; then GCPKG_BIN=" .. shquote(bundled) .. "; else GCPKG_BIN=gcpkg; fi"
    end
    local prefix = #envPrefix > 0 and (table.concat(envPrefix, " ") .. " ") or ""
    local remoteCmd = findBin .. "; exec " .. prefix .. "\"$GCPKG_BIN\" " .. table.concat(quotedArgs, " ")
    return ssh_argv(target, opts, remoteCmd)
end

return M
