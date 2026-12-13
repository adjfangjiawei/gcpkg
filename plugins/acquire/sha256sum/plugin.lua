-- GNU coreutils `sha256sum` Hasher Plugin (Red Line 4: strictly uses declared `ports/coreutils--gnu`!).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local cu = scope:dep("ports/coreutils--gnu/sha256sum") or scope:dep("ports/coreutils--gnu")
        local function resolve_bin()
            if cu and type(cu.bin_map) == "table" and cu.bin_map.sha256sum then
                return cu.bin_map.sha256sum
            end
            if cu and cu.prefix then
                for _, name in ipairs({ "sha256sum", "sha256sum.exe", "sha256sum.cmd" }) do
                    local cand = util.join(cu.prefix, "bin", name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: sha256sum missing from installed ports/coreutils--gnu/sha256sum")
        end
        local function sha256(path)
            local out, code = scope:capture({ resolve_bin(), "--", path }, { clean_env = true })
            if code ~= 0 then return nil end
            return tostring(out or ""):match("^(%x+)")
        end
        local function verify(path, expected)
            if not expected or expected == "" then return true end
            local got = sha256(path)
            if not got or got:lower() ~= tostring(expected):lower() then
                return false, got
            end
            return true, got
        end
        local api = { name = "sha256sum", sha256 = sha256, verify = verify }
        return {
            api = api,
            services = { hasher = { sha256sum = { name = "sha256sum", impl = api, priority = 50 } } },
        }
    end,
}
