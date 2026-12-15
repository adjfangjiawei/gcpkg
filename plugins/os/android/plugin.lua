-- Android OS Factor Plugin (Boundaries #64, #65, #66, #68, #76).
-- Distinguishes Android (`__ANDROID__`) from GNU/musl Linux, enforces Android API
-- level floor, API>=24 DT_RUNPATH rule, `/system/bin/linker64`, and 16K page alignment
-- required on Android 15+ (API 35+).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function read_build_prop_sdk(fs)
    for _, path in ipairs({ "/system/build.prop", "/vendor/build.prop" }) do
        if fs.isfile(path) then
            local text = fs.read(path) or ""
            local sdk = text:match("ro%.build%.version%.sdk%s*=%s*(%d+)")
            if sdk then return tonumber(sdk) end
        end
    end
    return nil
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local elf = scope:use("plugins/binfmt/elf")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function rpath_flags(relDir, apiLevel)
            local lvl = tonumber(apiLevel or facts.default_api_level or 29)
            -- Android dynamic linker only honored DT_RUNPATH ($ORIGIN) starting in API 24 (Nougat).
            if lvl < (tonumber(facts.rpath_min_api) or 24) then
                return {}
            end
            local rp = (relDir and relDir ~= "") and tostring(relDir) or "../lib"
            if rp:sub(1, 7) ~= "$ORIGIN" and rp:sub(1, 9) ~= "${ORIGIN}" and rp:sub(1, 1) ~= "/" then
                rp = "$ORIGIN/" .. rp
            end
            return { "-Wl,-rpath," .. rp }
        end

        local function linker_flags(apiLevel)
            local lvl = tonumber(apiLevel or facts.default_api_level or 29)
            -- Android 15+ (API 35) mandates 16 KiB ELF segment alignment for arm64 devices.
            if lvl >= 35 then
                return { "-Wl,-z,max-page-size=16384" }
            end
            return {}
        end

        local function verify_macros(macros)
            if not macros["__ANDROID__"] then
                return false, "Android target requires __ANDROID__ macro (got non-Android compiler)"
            end
            return true
        end

        local axis = {
            name = "os",
            priority = 10,
            probe_host = function(_, opts)
                opts = opts or {}
                local sdk = tonumber(opts.api_level) or read_build_prop_sdk(fs) or tonumber(facts.default_api_level) or 29
                local is32 = (tonumber(opts.bits) == 32) or (opts.arch == "armv7" or opts.arch == "x86")
                local interp = is32 and (facts.default_interp_32 or "/system/bin/linker")
                    or (facts.default_interp_64 or "/system/bin/linker64")
                return {
                    os = "android",
                    kernel = "linux",
                    userland = "android",
                    posix = true,
                    binfmt = "elf",
                    api_level = sdk,
                    interp = interp,
                    page_size = tonumber(opts.page_size) or (sdk >= 35 and 16384 or 4096),
                }
            end,
            inspect_artifact = function(_, prefix)
                local bins = elf.scan_prefix(prefix)
                local maxAlign, hasAndroidRel = 0, false
                local interps, rpaths = {}, {}
                for _, b in ipairs(bins) do
                    if b.max_load_align and b.max_load_align > maxAlign then maxAlign = b.max_load_align end
                    if b.android_rel then hasAndroidRel = true end
                    if b.interp then interps[#interps + 1] = b.interp end
                    for _, rp in ipairs(b.runpaths or {}) do rpaths[#rpaths + 1] = rp end
                end
                local uInterps, uRpaths = util.uniq(interps), util.uniq(rpaths)
                table.sort(uInterps)
                table.sort(uRpaths)
                return {
                    os = "android",
                    kernel = "linux",
                    binfmt = "elf",
                    binary_count = #bins,
                    max_load_align = maxAlign,
                    android_rel = hasAndroidRel,
                    interps = uInterps,
                    rpaths = uRpaths,
                }
            end,
            slot_key_part = function(f)
                local lvl = tonumber(f and f.api_level) or tonumber(facts.default_api_level) or 29
                local ps = tonumber(f and f.page_size) or 4096
                return string.format("android-api%d%s", lvl, ps > 4096 and ("-pg" .. tostring(ps)) or "")
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.os and host.os and art.os ~= host.os then
                    diags[#diags + 1] = { code = "E_OS_ABI_MISMATCH", message = "artifact os=" .. art.os .. " != host " .. host.os }
                end
                if art.api_level and host.api_level and tonumber(art.api_level) > tonumber(host.api_level) then
                    diags[#diags + 1] = {
                        code = "E_ANDROID_API_TOO_NEW",
                        message = "artifact built for Android API " .. tostring(art.api_level) .. " > device API " .. tostring(host.api_level),
                    }
                end
                local hPage = tonumber(host.page_size or 4096)
                local aAlign = tonumber(art.max_load_align or 0)
                if aAlign > 0 and hPage > aAlign then
                    diags[#diags + 1] = {
                        code = "E_PAGE_SIZE_MISMATCH",
                        message = "Android binary PT_LOAD p_align=" .. tostring(aAlign) .. " < device page_size=" .. tostring(hPage) .. " (pass -Wl,-z,max-page-size=16384)",
                    }
                end
                return diags
            end,
        }

        local api = {
            facts = facts,
            binfmt = elf,
            rpath_flags = rpath_flags,
            linker_flags = linker_flags,
            verify_macros = verify_macros,
            shared_lib_name = function(base) return "lib" .. base .. ".so" end, -- Android forbids versioned .so.N SONAMEs!
            static_lib_name = function(base) return "lib" .. base .. ".a" end,
            exe_name = function(base) return base end,
        }
        return {
            api = api,
            abi_axes = { axis },
            safety_policy = facts.safety_policy,
            os_runtime_hints = {
                os = facts.os,
                posix = facts.posix,
                lib_path_var = facts.lib_path_var,
                executable_extensions = facts.executable_extensions,
            },
            services = { os = { android = { name = "android", impl = api, priority = 10 } } },
        }
    end,
}
