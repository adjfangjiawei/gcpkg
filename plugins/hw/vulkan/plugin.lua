-- Vulkan Hardware ABI Axis Plugin (Boundaries #63, #64, #66, #76).
-- Pure Lua probing of Vulkan ICD manifests (`/usr/share/vulkan/icd.d/*.json`, `/etc/vulkan/icd.d/*.json`)
-- and loader shared library presence, plus cross-OS binary auditing for `libvulkan.so` / `vulkan-1.dll`.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local json = require("gcpkg.json")

local function matches_any(name, pats)
    local low = tostring(name or ""):lower()
    for _, pat in ipairs(pats or {}) do
        if tostring(name):match(pat) or low:match(pat) then return true end
    end
    return false
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local binfmt = scope:select_service("binfmt")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function probe_host_vulkan()
            local icds = {}
            for _, dir in ipairs(facts.icd_dirs or {}) do
                if fs.isdir(dir) then
                    local entries = fs.listdir(dir) or {}
                    table.sort(entries)
                    for _, entry in ipairs(entries) do
                        if entry:match("%.json$") then
                            local ok, doc = pcall(json.decode, fs.read(util.join(dir, entry)) or "")
                            if ok and type(doc) == "table" and type(doc.ICD) == "table" then
                                icds[#icds + 1] = {
                                    file = entry,
                                    library_path = doc.ICD.library_path,
                                    api_version = doc.ICD.api_version,
                                }
                            else
                                icds[#icds + 1] = { file = entry }
                            end
                        end
                    end
                end
            end
            local loader = nil
            for _, p in ipairs(facts.loader_paths or {}) do
                if fs.isfile(p) then loader = p; break end
            end
            return {
                has_loader = (loader ~= nil),
                loader_path = loader,
                icd_count = #icds,
                icds = icds,
            }
        end

        local function inspect_artifact(_, prefix)
            local usesVulkan = false
            local needed = {}
            if binfmt and binfmt.scan_prefix then
                for _, b in ipairs(binfmt.scan_prefix(prefix) or {}) do
                    for _, n in ipairs(b.needed or {}) do
                        if matches_any(n, facts.soname_patterns) then
                            usesVulkan = true
                            needed[#needed + 1] = n
                        end
                    end
                end
            end
            return { uses_vulkan = usesVulkan, needed = util.uniq(needed) }
        end

        local axis = {
            name = "hw_vulkan",
            priority = 62,
            probe_host = function() return probe_host_vulkan() end,
            inspect_artifact = inspect_artifact,
            slot_key_part = function() return "vulkan" end,
            compare_host = function(art, host)
                local diags = {}
                if art and art.uses_vulkan and not host.has_loader and (host.icd_count or 0) == 0 then
                    diags[#diags + 1] = {
                        code = "E_VULKAN_LOADER_MISSING",
                        message = "artifact links Vulkan (" .. table.concat(art.needed or {}, ", ")
                                  .. ") but target host has neither Vulkan loader nor ICD manifests",
                    }
                end
                return diags
            end,
        }

        local api = { facts = facts, probe = probe_host_vulkan }
        return {
            api = api,
            abi_axes = { axis },
            services = { hw = { vulkan = { name = "vulkan", impl = api, priority = 10 } } },
        }
    end,
}
