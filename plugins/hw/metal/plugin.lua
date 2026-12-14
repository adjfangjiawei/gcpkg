-- Apple Metal Hardware ABI Axis Plugin (Boundaries #63, #64, #66, #76).
-- Audits Mach-O load commands for Metal.framework / MetalPerformanceShaders.framework
-- and validates macOS minimum OS version via `plugins/os/macos`.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local macos = scope:use("plugins/os/macos")
        local macho = scope:select_service("binfmt")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function probe_host_metal(_, opts)
            local osInfo = (macos and macos.probe_host) and macos.probe_host(nil, opts) or { os = "macos" }
            local ver = osInfo.macos_version
            local supported = (osInfo.os == "macos")
            if supported and type(ver) == "string" and ver ~= "" and facts.min_macos then
                supported = (version.compare(ver, facts.min_macos) >= 0)
            end
            return {
                os = osInfo.os or "macos",
                macos_version = (type(ver) == "string" and ver ~= "") and ver or nil,
                has_metal = supported,
            }
        end

        local function inspect_artifact(_, prefix)
            local usesMetal = false
            local fws = {}
            if macho and macho.scan_prefix then
                for _, b in ipairs(macho.scan_prefix(prefix) or {}) do
                    for _, dep in ipairs(b.needed or {}) do
                        for _, pat in ipairs(facts.framework_patterns or {}) do
                            if tostring(dep):match(pat) then
                                usesMetal = true
                                fws[#fws + 1] = dep
                                break
                            end
                        end
                    end
                end
            end
            return { uses_metal = usesMetal, frameworks = util.uniq(fws) }
        end

        local axis = {
            name = "hw_metal",
            priority = 63,
            probe_host = function(_, opts) return probe_host_metal(nil, opts) end,
            inspect_artifact = inspect_artifact,
            slot_key_part = function() return "metal" end,
            compare_host = function(art, host)
                local diags = {}
                if not art or not art.uses_metal then return diags end
                if host.os ~= "macos" then
                    diags[#diags + 1] = {
                        code = "E_METAL_REQUIRES_MACOS",
                        message = "artifact links Apple Metal.framework which is only available on macOS",
                    }
                elseif host.has_metal == false then
                    diags[#diags + 1] = {
                        code = "E_METAL_MIN_OS",
                        message = "Metal requires macOS >= " .. tostring(facts.min_macos or "10.11")
                                  .. " (host is " .. tostring(host.macos_version) .. ")",
                    }
                end
                return diags
            end,
        }

        local api = { facts = facts, probe = probe_host_metal }
        return {
            api = api,
            abi_axes = { axis },
            services = { hw = { metal = { name = "metal", impl = api, priority = 10 } } },
        }
    end,
}
