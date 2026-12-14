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

        local function audit_patch_paths(patchFile, stripN, fsApi)
            local txt = fsApi.read(patchFile) or ""
            for line in (txt .. "\n"):gmatch("([^\r\n]*)\r?\n") do
                local raw = line:match("^%+%+%+%s+([^\t]+)") or line:match("^%-%-%-%s+([^\t]+)")
                if raw then
                    local p = util.trim(raw):gsub('^"(.*)"$', "%1")
                    if p ~= "/dev/null" and p ~= "" then
                        local norm = p:gsub("\\", "/")
                        if norm:sub(1, 1) == "/" or norm:match("^%a:") then
                            error("E_SANDBOX_VIOLATION: patch target uses absolute path '" .. p .. "' in " .. patchFile)
                        end
                        local stripped = norm
                        for _ = 1, stripN do
                            local slash = stripped:find("/", 1, true)
                            if slash then stripped = stripped:sub(slash + 1) else break end
                        end
                        for seg in stripped:gmatch("[^/]+") do
                            if seg == ".." then
                                error("E_SANDBOX_VIOLATION: patch target escapes srcDir ('" .. p .. "') in " .. patchFile)
                            end
                        end
                    end
                end
            end
        end

        local function apply(srcDir, patchFile, opts)
            opts = opts or {}
            local fsApi = opts.fs or fs
            local stripN = math.floor(tonumber(opts.strip or 1) or 1)
            audit_patch_paths(patchFile, stripN, fsApi)
            local plevel = tostring(stripN)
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
