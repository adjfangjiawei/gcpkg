-- GNU patch Applier Plugin (Red Line 4).
-- Strictly resolves `patch` from declared `ports/patch--gnu` (ZERO bare host fallback!).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local dep = scope:dep("ports/patch--gnu")

        local function patch_bin()
            if dep and type(dep.bin_map) == "table" and dep.bin_map.patch then
                return dep.bin_map.patch
            end
            if dep and dep.prefix then
                for _, name in ipairs({ "patch", "patch.exe", "patch.cmd" }) do
                    local cand = util.join(dep.prefix, "bin", name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: patch executable missing from installed ports/patch--gnu")
        end

        local function apply(srcDir, patchFile, opts)
            opts = opts or {}
            local plevel = tostring(opts.strip or 1)
            local bin = patch_bin()
            scope:exec({
                bin, "-p" .. plevel, "--batch", "--forward",
                "-d", srcDir, "-i", patchFile,
            }, { log = opts.log, clean_env = true })
            return true
        end

        local api = { name = "gnu-patch", apply = apply }
        return {
            api = api,
            services = { patcher = { ["gnu-patch"] = { name = "gnu-patch", impl = api, priority = 10 } } },
        }
    end,
}
