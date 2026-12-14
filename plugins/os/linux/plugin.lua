-- Linux OS Factor Plugin (Boundaries #64, #65, #66, #76, #78).
-- Pure filesystem & ELF binary auditing: reads `/proc/sys/kernel/osrelease` and
-- `/etc/os-release` directly (ZERO bare host `uname`/`getconf`/`ldd` calls!).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")

local function parse_os_release(text)
    local out = {}
    for _, line in ipairs(util.lines(text or "")) do
        local k, v = line:match("^([A-Z0-9_]+)=(.+)$")
        if k then
            v = v:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
            out[k] = v
        end
    end
    return out
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local elf = scope:use("plugins/binfmt/elf")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function read_kernel_release()
            if fs.isfile("/proc/sys/kernel/osrelease") then
                return util.trim(fs.read("/proc/sys/kernel/osrelease") or "")
            end
            return ""
        end

        local function read_distro()
            if fs.isfile("/etc/os-release") then
                local info = parse_os_release(fs.read("/etc/os-release"))
                return info.ID or "linux", info.VERSION_ID or ""
            end
            return "linux", ""
        end

        local function system_lib_dirs(arch)
            local ma = (facts.multiarch_map or {})[arch] or (tostring(arch or "x86_64") .. "-linux-gnu")
            local dirs = {}
            for _, tmpl in ipairs(facts.system_lib_dirs or {}) do
                local d = tostring(tmpl):gsub("{multiarch}", ma)
                if fs.isdir(d) then dirs[#dirs + 1] = d end
            end
            return util.uniq(dirs)
        end

        local function rpath_flags(relDir)
            local rp = (relDir and relDir ~= "") and tostring(relDir) or "../lib"
            if rp:sub(1, 7) ~= "$ORIGIN" and rp:sub(1, 9) ~= "${ORIGIN}" and rp:sub(1, 1) ~= "/" then
                rp = "$ORIGIN/" .. rp
            end
            return { "-Wl,-rpath," .. rp, "-Wl,--enable-new-dtags" }
        end

        local function verify_macros(macros)
            if not macros["__linux__"] then
                return false, "Linux target requires __linux__ macro"
            end
            if macros["__ANDROID__"] then
                return false, "compiler targets Android (__ANDROID__ defined), not GNU/musl Linux"
            end
            return true
        end

        local axis = {
            name = "os",
            priority = 10,
            probe_host = function(_, opts)
                opts = opts or {}
                local distroId, distroVer = read_distro()
                return {
                    os = "linux",
                    kernel = "linux",
                    posix = true,
                    binfmt = "elf",
                    distro = distroId,
                    distro_version = distroVer,
                    kernel_release = read_kernel_release(),
                    page_size = tonumber(opts.page_size) or tonumber(facts.default_page_size) or 4096,
                }
            end,
            inspect_artifact = function(_, prefix)
                local bins = elf.scan_prefix(prefix)
                local maxAlign = 0
                local rpaths, interps, comments = {}, {}, {}
                for _, b in ipairs(bins) do
                    if b.max_load_align and b.max_load_align > maxAlign then maxAlign = b.max_load_align end
                    if b.interp then interps[#interps + 1] = b.interp end
                    for _, rp in ipairs(b.rpaths or {}) do rpaths[#rpaths + 1] = rp end
                    for _, rp in ipairs(b.runpaths or {}) do rpaths[#rpaths + 1] = rp end
                    for _, c in ipairs(b.comments or {}) do comments[#comments + 1] = c end
                end
                local uRpaths, uInterps, uComments = util.uniq(rpaths), util.uniq(interps), util.uniq(comments)
                table.sort(uRpaths)
                table.sort(uInterps)
                table.sort(uComments)
                return {
                    os = "linux",
                    kernel = "linux",
                    binfmt = "elf",
                    binary_count = #bins,
                    max_load_align = maxAlign,
                    rpaths = uRpaths,
                    interps = uInterps,
                    comments = uComments,
                }
            end,
            slot_key_part = function(f)
                local ps = tonumber(f and f.page_size) or 4096
                return ps == 4096 and "linux" or ("linux-pg" .. tostring(ps))
            end,
            compare_host = function(art, host, manifestObj)
                local diags = {}
                if art.os and host.os and art.os ~= host.os then
                    diags[#diags + 1] = { code = "E_OS_ABI_MISMATCH", message = "artifact os=" .. art.os .. " != host " .. host.os }
                end
                local hPage = tonumber(host.page_size or 4096)
                local aAlign = tonumber(art.max_load_align or 0)
                if aAlign > 0 and hPage > aAlign then
                    diags[#diags + 1] = {
                        code = "E_PAGE_SIZE_MISMATCH",
                        message = "ELF PT_LOAD p_align=" .. tostring(aAlign) .. " incompatible with Linux host page_size=" .. tostring(hPage),
                    }
                end
                if manifestObj and manifestObj.min_kernel and host.kernel_release and host.kernel_release ~= "" then
                    local hostKVer = tostring(host.kernel_release):match("^(%d+%.%d+[%.%d]*)") or tostring(host.kernel_release)
                    if version.compare(manifestObj.min_kernel, hostKVer) > 0 then
                        diags[#diags + 1] = {
                            code = "E_KERNEL_TOO_OLD",
                            message = "artifact requires Linux kernel >= " .. tostring(manifestObj.min_kernel) .. " (host " .. host.kernel_release .. ")",
                        }
                    end
                end
                return diags
            end,
            needs_relocate = function(m, targetHost)
                local art = (m and m.abi and m.abi.axes and m.abi.axes.os) or {}
                for _, rp in ipairs(art.rpaths or {}) do
                    if m.prefix and rp:find(m.prefix, 1, true) then
                        return true, "ELF RPATH/RUNPATH embeds build prefix"
                    end
                end
                if targetHost and targetHost.interp and art.interps then
                    for _, ip in ipairs(art.interps) do
                        if ip ~= targetHost.interp then
                            return true, "ELF PT_INTERP differs from target host interpreter"
                        end
                    end
                end
                return false
            end,
        }

        local api = {
            facts = facts,
            binfmt = elf,
            rpath_flags = rpath_flags,
            verify_macros = verify_macros,
            system_lib_dirs = system_lib_dirs,
            shared_lib_name = function(base, ver)
                if ver and ver ~= "" then return "lib" .. base .. ".so." .. tostring(ver) end
                return "lib" .. base .. ".so"
            end,
            static_lib_name = function(base) return "lib" .. base .. ".a" end,
            exe_name = function(base) return base end,
        }
        return {
            api = api,
            abi_axes = { axis },
            services = { os = { linux = { name = "linux", impl = api, priority = 10 } } },
        }
    end,
}
