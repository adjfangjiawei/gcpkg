-- 7-Zip Archive Extractor Plugin (Boundaries #6, #71).
-- Strictly invokes `7zz`/`7z` from declared `ports/7zip--ip7zip` (ZERO host fallback!).
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local dep = scope:dep("ports/7zip--ip7zip")

        local function sevenz_bin()
            if dep and type(dep.bin_map) == "table" then
                if dep.bin_map["7zz"] then return dep.bin_map["7zz"] end
                if dep.bin_map["7z"] then return dep.bin_map["7z"] end
            end
            if dep and dep.prefix then
                for _, name in ipairs({ "7zz", "7z", "7zz.exe", "7z.exe", "7zz.cmd", "7z.cmd" }) do
                    local cand = util.join(dep.prefix, "bin", name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: 7zz/7z missing from installed ports/7zip--ip7zip")
        end

        local function move_tree(src, dst)
            if fs.rename(src, dst) then return end
            if fs.isdir(src) then
                fs.mkdirs(dst)
                for _, e in ipairs(fs.listdir(src) or {}) do
                    move_tree(util.join(src, e), util.join(dst, e))
                end
                fs.rm(src)
            else
                fs.copy(src, dst)
                fs.rm(src)
            end
        end

        local function extract(archive, dest, strip, opts)
            opts = opts or {}
            local bin = sevenz_bin()
            local stripN = strip == nil and 1 or math.floor(tonumber(strip) or 0)
            fs.mkdirs(dest)
            local nonce = tostring(os.time()) .. "-" .. tostring(math.random(100000, 999999))
            local target = (stripN > 0) and (dest .. ".7z-stage-" .. nonce) or dest
            if stripN > 0 then fs.rm(target); fs.mkdirs(target) end
            local args = { bin, "x", "-y", "-bd", "-o" .. target, archive }
            for _, pat in ipairs(opts.extract_paths or {}) do
                args[#args + 1] = tostring(pat)
            end
            local okRun, runErr = pcall(function()
                scope:exec(args, { log = opts.log, clean_env = true })
                if stripN > 0 then
                    -- Strip `stripN` leading path components uniformly across all extracted entries
                    -- (handles single top-level dir, multi-dir archives, and nested files cleanly).
                    local function collect_stripped(dir, depth)
                        local entries = fs.listdir(dir) or {}
                        for _, e in ipairs(entries) do
                            local p = util.join(dir, e)
                            if depth < stripN then
                                if fs.isdir(p) then
                                    collect_stripped(p, depth + 1)
                                end
                            else
                                move_tree(p, util.join(dest, e))
                            end
                        end
                    end
                    collect_stripped(target, 0)
                end
            end)
            if stripN > 0 then pcall(fs.rm, target) end
            if not okRun then error(runErr, 0) end
            return true
        end

        local api = { name = "7zip-archive", extract = extract }
        return {
            api = api,
            services = {
                container_7z = { ["7zip"] = { name = "7zip", impl = api, priority = 20 } },
                container_zip = { ["7zip"] = { name = "7zip", impl = api, priority = 20 } },
                extractor = { ["7zip"] = { name = "7zip", impl = api, priority = 30 } },
            },
        }
    end,
}
