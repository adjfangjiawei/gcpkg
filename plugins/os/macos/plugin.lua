-- macOS (Darwin) OS Factor Plugin (Boundaries #62, #64, #65, #66, #76, #78).
-- Reads `/System/Library/CoreServices/SystemVersion.plist` directly (ZERO bare `sw_vers`!),
-- inspects Mach-O `LC_BUILD_VERSION`/`LC_CODE_SIGNATURE`/`@loader_path`, enforces
-- Apple Silicon mandatory ad-hoc code signing and 16 KiB page size alignment.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")

local function read_macos_version(fs)
    local p = "/System/Library/CoreServices/SystemVersion.plist"
    if not fs.isfile(p) then return "" end
    local xml = fs.read(p) or ""
    local ver = xml:match("<key>ProductVersion</key>%s*<string>([^<]+)</string>")
    return ver or ""
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local macho = scope:use("plugins/binfmt/macho")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function rpath_flags(relDir)
            local rp = (relDir and relDir ~= "") and tostring(relDir) or "../lib"
            if rp:sub(1, 1) ~= "@" and rp:sub(1, 1) ~= "/" then
                rp = "@loader_path/" .. rp
            end
            return { "-Wl,-rpath," .. rp }
        end

        local function verify_macros(macros)
            if not (macros["__APPLE__"] and macros["__MACH__"]) then
                return false, "macOS target requires __APPLE__ and __MACH__ macros"
            end
            return true
        end

        local axis = {
            name = "os",
            priority = 10,
            probe_host = function(_, opts)
                opts = opts or {}
                local osVer = opts.macos_version or read_macos_version(fs)
                if type(osVer) ~= "string" or osVer == "" then osVer = nil end
                return {
                    os = "macos",
                    kernel = "darwin",
                    userland = "darwin",
                    posix = true,
                    binfmt = "macho",
                    macos_version = osVer,
                    interp = "/usr/lib/dyld",
                    page_size = tonumber(opts.page_size) or tonumber(facts.default_page_size) or 16384,
                }
            end,
            inspect_artifact = function(_, prefix)
                local bins = macho.scan_prefix(prefix)
                local maxMinOs = nil
                local unsignedArm64 = {}
                local rpaths = {}
                for _, b in ipairs(bins) do
                    if b.min_os and (not maxMinOs or version.compare(b.min_os, maxMinOs) > 0) then
                        maxMinOs = b.min_os
                    end
                    if b.arch == "aarch64" and not b.has_codesig then
                        unsignedArm64[#unsignedArm64 + 1] = b.path
                    end
                    for _, rp in ipairs(b.rpaths or {}) do rpaths[#rpaths + 1] = rp end
                end
                table.sort(unsignedArm64)
                local uRpaths = util.uniq(rpaths)
                table.sort(uRpaths)
                return {
                    os = "macos",
                    kernel = "darwin",
                    binfmt = "macho",
                    binary_count = #bins,
                    min_macos = maxMinOs,
                    unsigned_arm64 = unsignedArm64,
                    rpaths = uRpaths,
                }
            end,
            slot_key_part = function(f)
                local maj = tostring(f and (f.min_macos or f.macos_version) or ""):match("^(%d+)")
                return maj and ("macos" .. maj) or "macos"
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.os and host.os and art.os ~= host.os then
                    diags[#diags + 1] = { code = "E_OS_ABI_MISMATCH", message = "artifact os=" .. art.os .. " != host " .. host.os }
                end
                if art.min_macos and host.macos_version and host.macos_version ~= "" then
                    if version.compare(art.min_macos, host.macos_version) > 0 then
                        diags[#diags + 1] = {
                            code = "E_MACOS_MIN_VERSION",
                            message = "Mach-O LC_BUILD_VERSION requires macOS " .. art.min_macos .. " > host " .. host.macos_version,
                        }
                    end
                end
                if type(art.unsigned_arm64) == "table" and #art.unsigned_arm64 > 0 then
                    diags[#diags + 1] = {
                        code = "E_MACOS_UNSIGNED_ARM64",
                        message = "Apple Silicon Mach-O binary missing LC_CODE_SIGNATURE (run relocate/codesign): " .. art.unsigned_arm64[1],
                    }
                end
                return diags
            end,
            needs_relocate = function(m)
                local art = (m and m.abi and m.abi.axes and m.abi.axes.os) or {}
                if type(art.unsigned_arm64) == "table" and #art.unsigned_arm64 > 0 then
                    return true, "arm64 Mach-O requires codesign"
                end
                for _, rp in ipairs(art.rpaths or {}) do
                    if m.prefix and rp:find(m.prefix, 1, true) then
                        return true, "Mach-O LC_RPATH embeds build prefix"
                    end
                end
                return false
            end,
        }

        local api = {
            facts = facts,
            binfmt = macho,
            probe_host = axis.probe_host,
            rpath_flags = rpath_flags,
            verify_macros = verify_macros,
            shared_lib_name = function(base, ver)
                return ver and ("lib" .. base .. "." .. tostring(ver) .. ".dylib") or ("lib" .. base .. ".dylib")
            end,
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
            services = { os = { macos = { name = "macos", impl = api, priority = 10 } } },
        }
    end,
}
