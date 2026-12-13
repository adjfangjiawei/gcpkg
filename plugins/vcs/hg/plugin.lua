-- Mercurial (hg) VCS Plugin (Boundaries #71, #75).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local proxy = scope:use("plugins/acquire/proxy")
        local dep = scope:dep("ports/mercurial")

        local function hg_bin()
            if dep and type(dep.bin_map) == "table" and dep.bin_map.hg then
                return dep.bin_map.hg
            end
            if dep and dep.prefix then
                for _, name in ipairs({ "hg", "hg.exe" }) do
                    local cand = util.join(dep.prefix, "bin", name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: hg executable missing from installed ports/mercurial")
        end

        local function clone_source(url, ref, dest, opts)
            opts = opts or {}
            local cmd = { hg_bin(), "clone", "--noninteractive" }
            local p = proxy.active()
            if p and not p.disabled and p.url then
                local _, _, host, port = proxy.split_url(p.url)
                if host and port then
                    cmd[#cmd + 1] = "--config"
                    cmd[#cmd + 1] = "http_proxy.host=" .. host .. ":" .. tostring(port)
                end
            end
            local rev = opts.commit or ref
            if rev and rev ~= "" then
                cmd[#cmd + 1] = "-r"
                cmd[#cmd + 1] = tostring(rev)
            end
            cmd[#cmd + 1] = "--"
            cmd[#cmd + 1] = tostring(url)
            cmd[#cmd + 1] = dest
            fs.mkdirs(util.dirname(dest))
            scope:exec(cmd, { log = opts.log, env = proxy.env(nil, scope), clean_env = true })
        end

        local function head(repo)
            local out, code = scope:capture({ hg_bin(), "-R", repo, "id", "-i" }, { clean_env = true })
            if code ~= 0 then return nil end
            return util.trim(out or ""):gsub("%+$", "")
        end

        local api = { name = "hg", clone_source = clone_source, head = head }
        return {
            api = api,
            services = { vcs = { hg = { name = "hg", impl = api, priority = 20 } } },
        }
    end,
}
