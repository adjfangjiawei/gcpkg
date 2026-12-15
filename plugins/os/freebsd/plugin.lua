-- FreeBSD OS Factor Plugin (Boundaries #64, #65, #66, #76).
-- Audits ELF OSABI (`ELFOSABI_FREEBSD = 9`), `/libexec/ld-elf.so.1` interpreter,
-- FreeBSD major ABI compatibility (major release floor), and `$ORIGIN` RPATH.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")

local function read_freebsd_release(fs)
    if fs.isfile("/etc/os-release") then
        local txt = fs.read("/etc/os-release") or ""
        local ver = txt:match('VERSION_ID%s*=%s*"?([%d%.]+)"?')
        if ver then return ver end
    end
    return ""
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local elf = scope:use("plugins/binfmt/elf")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function rpath_flags(relDir)
            local rp = (relDir and relDir ~= "") and tostring(relDir) or "../lib"
            if rp:sub(1, 7) ~= "$ORIGIN" and rp:sub(1, 9) ~= "${ORIGIN}" and rp:sub(1, 1) ~= "/" then
                rp = "$ORIGIN/" .. rp
            end
            return { "-Wl,-rpath," .. rp, "-Wl,--enable-new-dtags" }
        end

        local function verify_macros(macros)
            if not macros["__FreeBSD__"] then
                return false, "FreeBSD target requires __FreeBSD__ macro"
            end
            return true
        end

        local axis = {
            name = "os",
            priority = 10,
            probe_host = function(_, opts)
                opts = opts or {}
                local rel = opts.freebsd_release or read_freebsd_release(fs)
                if type(rel) ~= "string" or rel == "" then rel = nil end
                return {
                    os = "freebsd",
                    kernel = "freebsd",
                    userland = "bsd",
                    posix = true,
                    binfmt = "elf",
                    freebsd_release = rel,
                    interp = facts.default_interp or "/libexec/ld-elf.so.1",
                    page_size = tonumber(opts.page_size) or tonumber(facts.default_page_size) or 4096,
                }
            end,
            inspect_artifact = function(_, prefix)
                local bins = elf.scan_prefix(prefix)
                local interps, rpaths, osabis = {}, {}, {}
                local maxAlign = 0
                for _, b in ipairs(bins) do
                    if b.max_load_align and b.max_load_align > maxAlign then maxAlign = b.max_load_align end
                    if b.osabi then osabis[#osabis + 1] = b.osabi end
                    if b.interp then interps[#interps + 1] = b.interp end
                    for _, rp in ipairs(b.runpaths or {}) do rpaths[#rpaths + 1] = rp end
                end
                local uOsabis, uInterps, uRpaths = util.uniq(osabis), util.uniq(interps), util.uniq(rpaths)
                table.sort(uOsabis)
                table.sort(uInterps)
                table.sort(uRpaths)
                return {
                    os = "freebsd",
                    kernel = "freebsd",
                    binfmt = "elf",
                    binary_count = #bins,
                    max_load_align = maxAlign,
                    osabis = uOsabis,
                    interps = uInterps,
                    rpaths = uRpaths,
                }
            end,
            slot_key_part = function(f)
                local maj = tostring(f and f.freebsd_release or ""):match("^(%d+)")
                return maj and ("freebsd" .. maj) or "freebsd"
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.os and host.os and art.os ~= host.os then
                    diags[#diags + 1] = { code = "E_OS_ABI_MISMATCH", message = "artifact os=" .. art.os .. " != host " .. host.os }
                end
                -- Verify ELF binaries actually carry ELFOSABI_FREEBSD (9)
                for _, abiByte in ipairs(art.osabis or {}) do
                    if abiByte ~= 9 and abiByte ~= 0 then
                        diags[#diags + 1] = {
                            code = "E_FREEBSD_ELFOSABI",
                            message = "unexpected ELF OSABI=" .. tostring(abiByte) .. " for FreeBSD (expected 9)",
                        }
                    end
                end
                if art.freebsd_release and host.freebsd_release and host.freebsd_release ~= "" then
                    if version.compare(art.freebsd_release, host.freebsd_release) > 0 then
                        diags[#diags + 1] = {
                            code = "E_FREEBSD_RELEASE_TOO_NEW",
                            message = "artifact targets FreeBSD " .. art.freebsd_release .. " > host " .. host.freebsd_release,
                        }
                    end
                end
                return diags
            end,
        }

        local api = {
            facts = facts,
            binfmt = elf,
            rpath_flags = rpath_flags,
            verify_macros = verify_macros,
            shared_lib_name = function(base, ver)
                return ver and ("lib" .. base .. ".so." .. tostring(ver)) or ("lib" .. base .. ".so")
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
            services = { os = { freebsd = { name = "freebsd", impl = api, priority = 10 } } },
        }
    end,
}
