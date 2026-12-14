-- Vulkan Hardware ABI Axis Plugin (Boundaries #63, #64, #66, #76, #87).
-- Port-First: Vulkan Loader (`libvulkan.so.1`) & Headers come from Store ports
-- (`ports/vulkan--khronosgroup` + `ports/vulkan--khronosgroup/headers`), NEVER from
-- scanning host `/usr/lib`!
-- Host probing is strictly limited to read-only GPU vendor ICD JSON manifests
-- (`/usr/share/vulkan/icd.d/*.json`, `/etc/vulkan/icd.d/*.json`).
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

        local function store_loader_dep()
            return scope:dep("ports/vulkan--khronosgroup")
        end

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
            local loaderDep = store_loader_dep()
            return {
                has_loader = (loaderDep ~= nil),
                loader_provider = loaderDep and "store" or "none",
                loader_prefix = loaderDep and loaderDep.prefix or nil,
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
            compare_host = function(art, host, manifestObj)
                local diags = {}
                if art and art.uses_vulkan then
                    local hasStoreLoader = (host and host.has_loader == true) or (store_loader_dep() ~= nil)
                    if not hasStoreLoader and type(manifestObj) == "table" then
                        for _, rk in ipairs(manifestObj.runtime_deps or {}) do
                            if tostring(rk):find("vulkan", 1, true) then
                                hasStoreLoader = true; break
                            end
                        end
                    end
                    if not hasStoreLoader then
                        diags[#diags + 1] = {
                            code = "E_VULKAN_LOADER_MISSING",
                            message = "artifact links Vulkan (" .. table.concat(art.needed or {}, ", ")
                                      .. ") but Store runtime closure lacks ports/vulkan--khronosgroup loader",
                        }
                    end
                end
                return diags
            end,
        }

        local api = {
            facts = facts,
            probe = probe_host_vulkan,
            loader_dep = store_loader_dep,
            headers_dep = function() return scope:dep("ports/vulkan--khronosgroup/headers") end,
        }
        return {
            api = api,
            abi_axes = { axis },
            services = { hw = { vulkan = { name = "vulkan", impl = api, priority = 10 } } },
        }
    end,
}
