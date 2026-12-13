-- macOS Mach-O Relocator & Apple Silicon Ad-Hoc Codesigner Plugin (Boundary #62).
-- Rewrites embedded store LC_RPATH via `install_name_tool` and ALWAYS re-signs arm64
-- Mach-O binaries with `codesign --force --sign -` so macOS kernel never SIGKILLs them!
local util = require("gcpkg.util")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local macho = scope:use("plugins/binfmt/macho")
        local csDep = scope:dep("sys-ports/codesign-cli")

        local function tool_bin(name)
            if csDep and type(csDep.bin_map) == "table" and csDep.bin_map[name] then
                return csDep.bin_map[name]
            end
            if csDep and csDep.prefix then
                local cand = util.join(csDep.prefix, "bin", name)
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: '" .. name .. "' missing from installed sys-ports/codesign-cli")
        end

        local function relocate_prefix(prefix, oldStore, newStore, opts, report)
            opts = opts or {}
            local bins = macho.scan_prefix(prefix)
            if #bins == 0 then return 0 end
            local intBin = tool_bin("install_name_tool")
            local csBin = tool_bin("codesign")
            local patched = 0

            for _, b in ipairs(bins) do
                local modified = false
                for _, rp in ipairs(b.rpaths or {}) do
                    if oldStore and oldStore ~= "" and rp:sub(1, #oldStore) == oldStore then
                        local newRp = newStore .. rp:sub(#oldStore + 1)
                        if not opts.dry_run then
                            local rc = scope:exec({ intBin, "-rpath", rp, newRp, b.path }, { check = false, clean_env = true })
                            if rc == 0 then modified = true
                            elseif report and report.warnings then
                                report.warnings[#report.warnings + 1] = "install_name_tool failed on " .. b.path
                            end
                        else
                            modified = true
                        end
                    end
                end
                if modified or (b.arch == "aarch64" and not b.has_codesig) then
                    if not opts.dry_run then
                        local rc = scope:exec({ csBin, "--force", "--sign", "-", b.path }, { check = false, clean_env = true })
                        if rc == 0 then modified = true
                        elseif report and report.warnings then
                            report.warnings[#report.warnings + 1] = "codesign --force --sign - failed on " .. b.path
                        end
                    else
                        modified = true
                    end
                end
                if modified then patched = patched + 1 end
            end
            return patched
        end

        local api = { name = "codesign", relocate_prefix = relocate_prefix }
        return {
            api = api,
            services = {
                relocator_binary = { codesign = { name = "codesign", impl = api, priority = 10 } },
            },
        }
    end,
}
