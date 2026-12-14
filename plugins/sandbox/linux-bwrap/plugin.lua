-- Linux Bubblewrap OS Sandbox Plugin (`plugins/sandbox/linux-bwrap`) (Boundaries #69, #75).
-- Wraps subprocess invocations with isolated namespaces (`--unshare-all`, `--die-with-parent`),
-- explicit read-only binds for store prefixes, explicit read-write binds for declared write roots,
-- and network isolation unless `permissions.net == true`.
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local bwrapDep = scope:dep("ports/bubblewrap")

        local function bwrap_bin()
            if bwrapDep and type(bwrapDep.bin_map) == "table" and bwrapDep.bin_map.bwrap then
                return bwrapDep.bin_map.bwrap
            end
            if bwrapDep and bwrapDep.prefix then
                local cand = util.join(bwrapDep.prefix, "bin", "bwrap")
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: bwrap binary not found in installed ports/bubblewrap")
        end

        local function validate_abs_path(p, label)
            if type(p) ~= "string" or p == "" or p:sub(1, 1) == "-" then
                error("E_SANDBOX_INVALID_PATH: invalid " .. label .. " path '" .. tostring(p) .. "'")
            end
            return p
        end

        local function wrap_command(argv, policy)
            if type(argv) ~= "table" or #argv == 0 then
                error("E_SANDBOX_EMPTY_ARGV: wrap_command requires a non-empty argv list")
            end
            policy = policy or {}
            local cmd = {
                bwrap_bin(),
                "--unshare-all",
                "--die-with-parent",
                "--new-session",
                "--proc", "/proc",
                "--dev", "/dev",
            }
            if policy.tmpfs_tmp ~= false then
                cmd[#cmd + 1] = "--tmpfs"
                cmd[#cmd + 1] = "/tmp"
            end
            if policy.net == true then
                cmd[#cmd + 1] = "--share-net"
            end
            local roList = util.uniq(policy.ro_binds or {})
            table.sort(roList)
            for _, ro in ipairs(roList) do
                validate_abs_path(ro, "ro_bind")
                if fs.exists(ro) then
                    cmd[#cmd + 1] = "--ro-bind"
                    cmd[#cmd + 1] = ro
                    cmd[#cmd + 1] = ro
                end
            end
            local rwList = util.uniq(policy.rw_binds or {})
            table.sort(rwList)
            for _, rw in ipairs(rwList) do
                validate_abs_path(rw, "rw_bind")
                if fs.exists(rw) then
                    cmd[#cmd + 1] = "--bind"
                    cmd[#cmd + 1] = rw
                    cmd[#cmd + 1] = rw
                end
            end
            if type(policy.env) == "table" then
                if policy.clear_env ~= false then
                    cmd[#cmd + 1] = "--clearenv"
                end
                local ekeys = {}
                for k in pairs(policy.env) do
                    if type(k) == "string" and k ~= "" then ekeys[#ekeys + 1] = k end
                end
                table.sort(ekeys)
                for _, k in ipairs(ekeys) do
                    cmd[#cmd + 1] = "--setenv"
                    cmd[#cmd + 1] = k
                    cmd[#cmd + 1] = tostring(policy.env[k])
                end
            end
            if policy.cwd and policy.cwd ~= "" then
                validate_abs_path(policy.cwd, "cwd")
                cmd[#cmd + 1] = "--chdir"
                cmd[#cmd + 1] = policy.cwd
            end
            cmd[#cmd + 1] = "--"
            for _, a in ipairs(argv) do cmd[#cmd + 1] = tostring(a) end
            return cmd
        end

        local api = {
            name = "linux-bwrap",
            bwrap_bin = bwrap_bin,
            wrap_command = wrap_command,
        }
        return {
            api = api,
            services = {
                os_sandbox = {
                    linux_bwrap = { name = "linux-bwrap", impl = api, priority = 10 },
                },
            },
        }
    end,
}
