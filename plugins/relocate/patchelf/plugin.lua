-- ELF Binary Relocator Plugin (Red Line 4, Boundaries #1, #27).
-- Strictly uses `patchelf` from declared `ports/patchelf--nixos` and pure Lua ELF scanning
-- from `plugins/binfmt/elf` (ZERO bare host `patchelf`, ZERO `ldd`, ZERO store coupling!).
local util = require("gcpkg.util")

local function rewrite_rpath_list(rpaths, oldStore, newStore)
    local out, changed = {}, false
    local oldNorm = tostring(oldStore or ""):gsub("\\", "/"):gsub("/+$", "")
    local newNorm = tostring(newStore or ""):gsub("\\", "/"):gsub("/+$", "")
    for _, raw in ipairs(rpaths or {}) do
        for seg in tostring(raw):gmatch("[^:]+") do
            if oldNorm ~= "" and (seg == oldNorm or seg:sub(1, #oldNorm + 1) == oldNorm .. "/") then
                seg = newNorm .. seg:sub(#oldNorm + 1)
                changed = true
            end
            out[#out + 1] = seg
        end
    end
    return table.concat(util.uniq(out), ":"), changed
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local elf = scope:use("plugins/binfmt/elf")
        local peDep = scope:dep("ports/patchelf--nixos")

        local function patchelf_bin()
            if peDep and type(peDep.bin_map) == "table" and peDep.bin_map.patchelf then
                return peDep.bin_map.patchelf
            end
            if peDep and peDep.prefix then
                local cand = util.join(peDep.prefix, "bin", "patchelf")
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: patchelf missing from installed ports/patchelf--nixos")
        end

        local function relocate_prefix(prefix, oldStore, newStore, opts, report)
            opts = opts or {}
            local bins = elf.scan_prefix(prefix)
            if #bins == 0 then return 0 end
            local bin = patchelf_bin()
            local targetInterp = opts.target_host and (opts.target_host.interp or (opts.target_host.axes and opts.target_host.axes.libc and opts.target_host.axes.libc.interp))
            local patched = 0

            for _, b in ipairs(bins) do
                local didPatch = false
                local curRpaths = util.concat(b.runpaths or {}, b.rpaths or {})
                local newRpath, changed = rewrite_rpath_list(curRpaths, oldStore, newStore)
                if changed then
                    if not opts.dry_run then
                        local rc = scope:exec({ bin, "--set-rpath", newRpath, b.path }, { check = false, clean_env = true })
                        if rc == 0 then didPatch = true
                        elseif report and report.warnings then
                            report.warnings[#report.warnings + 1] = "patchelf --set-rpath failed on " .. b.path
                        end
                    else
                        didPatch = true
                    end
                end
                if targetInterp and targetInterp ~= "" and b.interp and b.interp ~= "" and b.interp ~= targetInterp then
                    if not opts.dry_run then
                        local rc = scope:exec({ bin, "--set-interpreter", targetInterp, b.path }, { check = false, clean_env = true })
                        if rc == 0 then didPatch = true
                        elseif report and report.warnings then
                            report.warnings[#report.warnings + 1] = "patchelf --set-interpreter failed on " .. b.path
                        end
                    else
                        didPatch = true
                    end
                end
                if didPatch then patched = patched + 1 end
            end
            return patched
        end

        local api = { name = "patchelf", relocate_prefix = relocate_prefix }
        return {
            api = api,
            services = {
                relocator_binary = { patchelf = { name = "patchelf", impl = api, priority = 10 } },
            },
        }
    end,
}
