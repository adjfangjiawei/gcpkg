-- Windows (Win32) OS Factor Plugin (Boundaries #64, #65, #66, #76).
-- Audits PE32/PE32+ import DLLs, enforces Win32 naming (`.dll`/`.lib`/`.exe`),
-- `;` PATH separation, and detects CRT mixing (`ucrtbase.dll` vs `msvcrt.dll`).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local pe = scope:use("plugins/binfmt/pe")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function verify_macros(macros)
            if not macros["_WIN32"] then
                return false, "Windows target requires _WIN32 macro"
            end
            return true
        end

        local axis = {
            name = "os",
            priority = 10,
            probe_host = function(_, opts)
                opts = opts or {}
                return {
                    os = "windows",
                    kernel = "windows",
                    userland = "win32",
                    posix = false,
                    binfmt = "pe",
                    page_size = tonumber(opts.page_size) or 4096,
                }
            end,
            inspect_artifact = function(_, prefix)
                local bins = pe.scan_prefix(prefix)
                local imports = {}
                local arches = {}
                for _, b in ipairs(bins) do
                    if b.arch then arches[#arches + 1] = b.arch end
                    for _, dll in ipairs(b.needed or {}) do
                        imports[#imports + 1] = dll:lower()
                    end
                end
                local uArches, uImports = util.uniq(arches), util.uniq(imports)
                table.sort(uArches)
                table.sort(uImports)
                return {
                    os = "windows",
                    kernel = "windows",
                    binfmt = "pe",
                    binary_count = #bins,
                    pe_arches = uArches,
                    dll_imports = uImports,
                }
            end,
            slot_key_part = function() return "windows" end,
            compare_host = function(art, host)
                local diags = {}
                if art.os and host.os and art.os ~= host.os then
                    diags[#diags + 1] = { code = "E_OS_ABI_MISMATCH", message = "artifact os=" .. art.os .. " != host " .. host.os }
                end
                local hasUcrt, hasMsvcrt = false, false
                for _, dll in ipairs(art.dll_imports or {}) do
                    local low = tostring(dll):lower()
                    if low == "ucrtbase.dll" or low:match("^api%-ms%-win%-crt%-") then
                        hasUcrt = true
                    elseif low == "msvcrt.dll" then
                        hasMsvcrt = true
                    end
                end
                if hasUcrt and hasMsvcrt then
                    diags[#diags + 1] = {
                        code = "E_WINDOWS_CRT_MIXING",
                        message = "artifact mixes incompatible Windows CRTs (ucrtbase.dll and msvcrt.dll)",
                    }
                end
                return diags
            end,
        }

        local api = {
            facts = facts,
            binfmt = pe,
            rpath_flags = function() return {} end, -- Windows uses DLL co-location / PATH, no ELF RPATH
            verify_macros = verify_macros,
            shared_lib_name = function(base) return base .. ".dll" end,
            static_lib_name = function(base) return base .. ".lib" end,
            exe_name = function(base) return base .. ".exe" end,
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
            services = { os = { windows = { name = "windows", impl = api, priority = 10 } } },
        }
    end,
}
