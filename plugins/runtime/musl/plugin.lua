-- musl libc Runtime ABI Axis Plugin (Boundaries #46, #64, #66, #76).
-- Detects `/lib/ld-musl-<arch>.so.1` directly via filesystem (ZERO bare `ldd`!),
-- audits ELF binaries for musl interpreter/SONAME, and rejects glibc binaries on musl hosts!
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local elf = scope:use("plugins/binfmt/elf")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function find_musl_loader(opts)
            opts = opts or {}
            -- Port-First / Sysroot-First: check explicit sysroot before host `/lib/ld-musl-*`
            if opts.sysroot and opts.sysroot ~= "" then
                for _, cand in ipairs(facts.interp_candidates or {}) do
                    local sc = util.join(opts.sysroot, cand:gsub("^/", ""))
                    if fs.isfile(sc) then return sc, "sysroot" end
                end
            end
            local arch = opts.arch
            local cands = facts.interp_candidates or {}
            if arch and arch ~= "" then
                for _, cand in ipairs(cands) do
                    if cand:find(arch, 1, true) and fs.isfile(cand) then return cand, "host" end
                end
            end
            for _, cand in ipairs(cands) do
                if fs.isfile(cand) then return cand, "host" end
            end
            return nil, "none"
        end

        local axis = {
            name = "libc",
            priority = 30,
            probe_host = function(_, opts)
                opts = opts or {}
                local loader = find_musl_loader(opts)
                local ver = opts.libc_version
                if not ver and loader then
                    local raw = fs.read(loader) or ""
                    ver = raw:match("musl libc[^\0\r\n]*\0Version (%d+%.%d+[%.%d]*)")
                       or raw:match("Version (%d+%.%d+%.%d+)")
                end
                return {
                    libc = "musl",
                    libc_version = ver,
                    interp = loader,
                    supports_ring3_drivers = false,
                }
            end,
            inspect_artifact = function(_, prefix)
                local bins = elf.scan_prefix(prefix)
                local hasMusl, hasGlibc, hasBionic = false, false, false
                for _, b in ipairs(bins) do
                    if b.interp then
                        if b.interp:find("ld%-musl") then hasMusl = true
                        elseif b.interp:find("ld%-linux") or b.interp:find("ld64%.so%.2") then hasGlibc = true
                        elseif b.interp:find("/system/bin/linker") then hasBionic = true end
                    end
                    for _, n in ipairs(b.needed or {}) do
                        if n:match("^libc%.musl%-") then hasMusl = true
                        elseif n == "libc.so.6" then hasGlibc = true end
                    end
                end
                local foundList = {}
                if hasMusl then foundList[#foundList + 1] = "musl" end
                if hasGlibc then foundList[#foundList + 1] = "glibc" end
                if hasBionic then foundList[#foundList + 1] = "bionic" end
                return {
                    libc = foundList[1],
                    mixed_libc = (#foundList > 1) and foundList or nil,
                }
            end,
            slot_key_part = function() return "musl" end,
            compare_host = function(art, host)
                local diags = {}
                if art.mixed_libc then
                    diags[#diags + 1] = {
                        code = "E_LIBC_MISMATCH",
                        message = "artifact mixes incompatible libcs: " .. table.concat(art.mixed_libc, ", "),
                    }
                end
                if art.libc and host.libc and art.libc ~= host.libc then
                    diags[#diags + 1] = {
                        code = "E_LIBC_MISMATCH",
                        message = "artifact links " .. tostring(art.libc) .. " which cannot execute on musl host",
                    }
                end
                return diags
            end,
            compare_graph = function(nodes)
                local seen, diags = nil, {}
                for _, n in ipairs(nodes or {}) do
                    local lc = n.abi and n.abi.axes and n.abi.axes.libc and n.abi.axes.libc.libc
                    if lc then
                        if seen and seen ~= lc then
                            diags[#diags + 1] = {
                                code = "E_LIBC_MISMATCH",
                                message = "cannot mix libc '" .. seen .. "' and '" .. lc .. "' in a single link closure",
                            }
                        end
                        seen = lc
                    end
                end
                return diags
            end,
        }

        local api = { facts = facts, find_loader = find_musl_loader }
        return {
            api = api,
            abi_axes = { axis },
            services = { libc = { musl = { name = "musl", impl = api, priority = 20 } } },
        }
    end,
}
