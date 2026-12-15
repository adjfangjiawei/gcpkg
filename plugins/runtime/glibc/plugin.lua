-- GNU libc (glibc) Runtime ABI Axis Plugin (Boundaries #64, #66, #76, #78).
-- Pure Lua ELF inspection (ZERO bare `ldd`/`getconf`/`strings` host commands!):
--   - Probes host glibc version by scanning `GLIBC_2.xx` symbol version tags in `libc.so.6`;
--   - Audits artifacts via `plugins/binfmt/elf` `.gnu.version_r` (`verneed`) + `PT_INTERP`;
--   - Enforces glibc backward-compatible version floor (`E_GLIBC_VERSION_TOO_NEW`).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")

local function scan_max_glibc_in_bytes(data)
    if type(data) ~= "string" then return nil end
    local best = nil
    for ver in data:gmatch("GLIBC_(%d+%.%d+[%.%d]*)") do
        if not best or version.compare(ver, best) > 0 then
            best = ver
        end
    end
    return best
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local elf = scope:use("plugins/binfmt/elf")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local _libcScanCache = {}
        local function probe_host_glibc(opts)
            opts = opts or {}
            local foundInterp = nil
            local interpsMap = facts.host_interps or {}
            local archOrder = {}
            if opts.arch and interpsMap[opts.arch] then
                archOrder[#archOrder + 1] = opts.arch
            end
            for _, k in ipairs(util.keys(interpsMap)) do
                if k ~= opts.arch then archOrder[#archOrder + 1] = k end
            end
            for _, archKey in ipairs(archOrder) do
                for _, p in ipairs(interpsMap[archKey] or {}) do
                    if fs.isfile(p) then foundInterp = p; break end
                end
                if foundInterp then break end
            end
            local maxVer = opts.libc_version
            if not maxVer then
                local paths = facts.libc_paths or {}
                local ordered = {}
                if opts.arch then
                    for _, cand in ipairs(paths) do
                        if cand:find(opts.arch, 1, true) then ordered[#ordered + 1] = cand end
                    end
                end
                for _, cand in ipairs(paths) do
                    if not (opts.arch and cand:find(opts.arch, 1, true)) then
                        ordered[#ordered + 1] = cand
                    end
                end
                for _, cand in ipairs(ordered) do
                    if fs.isfile(cand) then
                        local ck = cand .. ":" .. tostring(fs.size(cand) or 0) .. ":" .. tostring(fs.mtime(cand) or 0)
                        if _libcScanCache[ck] ~= nil then
                            maxVer = _libcScanCache[ck] or nil
                        else
                            local raw = fs.read(cand)
                            maxVer = scan_max_glibc_in_bytes(raw)
                            _libcScanCache[ck] = maxVer or false
                        end
                        if maxVer then break end
                    end
                end
            end
            return {
                libc = "glibc",
                libc_version = maxVer,
                interp = foundInterp,
                supports_ring3_drivers = true,
            }
        end

        local function inspect_artifact(_, prefix)
            local bins = elf.scan_prefix(prefix)
            local maxReq = nil
            local usesGlibc, usesMusl, usesBionic = false, false, false
            local interps = {}
            for _, b in ipairs(bins) do
                if b.interp then
                    if b.interp:find("ld%-linux") or b.interp:find("ld64%.so%.2") then
                        usesGlibc = true
                        interps[#interps + 1] = b.interp
                    elseif b.interp:find("ld%-musl") then
                        usesMusl = true
                        interps[#interps + 1] = b.interp
                    elseif b.interp:find("/system/bin/linker") then
                        usesBionic = true
                        interps[#interps + 1] = b.interp
                    end
                end
                for _, n in ipairs(b.needed or {}) do
                    if n == "libc.so.6" or n:match("^ld%-linux") or n == "ld64.so.2" then
                        usesGlibc = true
                    elseif n:match("^libc%.musl%-") then
                        usesMusl = true
                    elseif n == "libc.so" and usesBionic then
                        usesBionic = true
                    end
                end
                for _, vn in ipairs(b.verneed or {}) do
                    local tag = tostring(vn.version or "")
                    local v = tag:match("^GLIBC_(%d+%.%d+[%.%d]*)$")
                    if v then
                        usesGlibc = true
                        if not maxReq or version.compare(v, maxReq) > 0 then maxReq = v end
                    end
                end
            end
            local foundList = {}
            if usesGlibc then foundList[#foundList + 1] = "glibc" end
            if usesMusl then foundList[#foundList + 1] = "musl" end
            if usesBionic then foundList[#foundList + 1] = "bionic" end
            local uniqInterps = util.uniq(interps)
            table.sort(uniqInterps)
            return {
                libc = foundList[1],
                mixed_libc = (#foundList > 1) and foundList or nil,
                max_glibc = maxReq,
                interps = uniqInterps,
            }
        end

        local axis = {
            name = "libc",
            priority = 30,
            probe_host = function(_, opts) return probe_host_glibc(opts) end,
            inspect_artifact = inspect_artifact,
            slot_key_part = function(f)
                if f and f.libc_version_floor then
                    return "glibc-" .. tostring(f.libc_version_floor)
                end
                return "glibc"
            end,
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
                        message = "artifact links " .. tostring(art.libc) .. " != target host " .. tostring(host.libc),
                    }
                end
                local req = art.max_glibc or art.libc_version
                local have = host.libc_version
                if req and have and version.compare(req, have) > 0 then
                    diags[#diags + 1] = {
                        code = "E_GLIBC_VERSION_TOO_NEW",
                        message = "artifact requires GLIBC_" .. tostring(req) .. " > target host glibc " .. tostring(have),
                    }
                end
                return diags
            end,
            compare_graph = function(nodes)
                local seen = nil
                local diags = {}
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

        local api = { facts = facts, probe = probe_host_glibc }
        return {
            api = api,
            abi_axes = { axis },
            services = { libc = { glibc = { name = "glibc", impl = api, priority = 10 } } },
        }
    end,
}
