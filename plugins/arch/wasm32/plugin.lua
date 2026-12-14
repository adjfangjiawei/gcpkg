-- WebAssembly 32-bit Architecture Factor Plugin (Boundaries #64, #65, #68).
-- Validates wasm32 MVP / bulk-memory / simd128 feature levels and audits `.wasm` modules
-- including `target_features` and `memory64` via `plugins/binfmt/wasm`.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local wasmFmt = scope:use("plugins/binfmt/wasm")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local ranks = facts.isa_ranks or {}
        local defaultLvl = facts.default_isa or facts.default_level or "mvp"

        local function isa_rank(lvl)
            local k = tostring(lvl or defaultLvl):lower()
            if ranks[k] ~= nil then return tonumber(ranks[k]) end
            return nil
        end

        local function isa_compatible(reqLvl, _, hostLvl)
            local rl, hl = tostring(reqLvl or defaultLvl):lower(), tostring(hostLvl or defaultLvl):lower()
            local rr, hr = isa_rank(rl), isa_rank(hl)
            if not rr then
                if rl ~= hl then
                    return false, "wasm32 module requires unrecognized ISA level '" .. rl .. "'"
                end
            elseif not hr or rr > hr then
                return false, "wasm32 module requires " .. rl .. " > runtime " .. hl
            end
            return true, nil
        end

        local function compiler_flags(isa)
            local out = {}
            local l = tostring(isa or defaultLvl):lower()
            if l == "simd128" then
                out[#out + 1] = "-msimd128"
                out[#out + 1] = "-mbulk-memory"
            elseif l == "bulk-memory" then
                out[#out + 1] = "-mbulk-memory"
            end
            return out
        end

        local function verify_macros(macros)
            if not macros["__wasm32__"] then
                return false, "wasm32 target requires __wasm32__ macro"
            end
            if macros["__wasm64__"] then
                return false, "compiler targets 64-bit wasm64, not 32-bit wasm32"
            end
            return true
        end

        local function identity_part(f)
            return "wasm32-" .. tostring((f and f.isa) or defaultLvl):lower()
        end

        local axis = {
            name = "arch",
            priority = 20,
            identity_part = identity_part,
            slot_key_part = identity_part,
            runtime_requirement = function(f)
                return {
                    arch = "wasm32",
                    bits = 32,
                    endian = "little",
                    abi = "wasm32",
                    isa = tostring((f and f.isa) or defaultLvl):lower(),
                }
            end,
            probe_host = function(_, opts)
                opts = opts or {}
                return {
                    arch = "wasm32",
                    family = "wasm",
                    bits = 32,
                    endian = "little",
                    abi = "wasm32",
                    isa = opts.isa or defaultLvl,
                }
            end,
            inspect_artifact = function(_, prefix)
                local mods = wasmFmt.scan_prefix(prefix) or {}
                local arches, feats, maxIsa, maxRank = {}, {}, "mvp", 1
                for _, m in ipairs(mods) do
                    if m.arch then arches[#arches + 1] = m.arch end
                    for _, ft in ipairs(m.target_features or {}) do
                        feats[#feats + 1] = ft
                        local r = isa_rank(ft)
                        if r and r > maxRank then maxRank, maxIsa = r, ft end
                    end
                end
                return {
                    arch = "wasm32",
                    bits = 32,
                    endian = "little",
                    wasm_module_count = #mods,
                    observed_arches = util.uniq(arches),
                    target_features = util.uniq(feats),
                    isa = (#mods > 0) and maxIsa or nil,
                }
            end,
            satisfies_declared = function(obs, decl)
                local diags = {}
                if type(obs) ~= "table" then return diags end
                for _, a in ipairs(obs.observed_arches or {}) do
                    if a ~= "wasm32" then
                        diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "observed module arch='" .. tostring(a) .. "' inside wasm32 slot" }
                    end
                end
                if obs.isa and type(decl) == "string" then
                    local declLvl = decl:match("^wasm32%-(.+)$") or "mvp"
                    local ok, err = isa_compatible(obs.isa, nil, declLvl)
                    if not ok then
                        diags[#diags + 1] = { code = "E_ISA_INCOMPATIBLE", message = "observed wasm32 target_features exceed declared slot: " .. tostring(err) }
                    end
                end
                return diags
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.arch and host.arch and art.arch ~= host.arch then
                    diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "artifact arch=" .. tostring(art.arch) .. " != wasm32" }
                end
                local ok, err = isa_compatible(art.isa, nil, host.isa)
                if not ok then diags[#diags + 1] = { code = "E_ISA_INCOMPATIBLE", message = err } end
                return diags
            end,
            compare_graph = function(nodes)
                local diags, seenArch = {}, nil
                for _, n in ipairs(nodes or {}) do
                    local a = n and n.abi and n.abi.axes and n.abi.axes.arch
                    if type(a) == "table" and a.arch then
                        if seenArch and seenArch ~= a.arch then
                            diags[#diags + 1] = { code = "E_ARCH_ABI_MISMATCH", message = "mixed architectures in link closure: " .. seenArch .. " vs " .. a.arch }
                        end
                        seenArch = a.arch
                    end
                end
                return diags
            end,
        }

        local api = {
            facts = facts,
            isa_rank = isa_rank,
            isa_compatible = isa_compatible,
            compiler_flags = compiler_flags,
            verify_macros = verify_macros,
        }
        return {
            api = api,
            abi_axes = { axis },
            services = { arch = { wasm32 = { name = "wasm32", impl = api, priority = 20 } } },
        }
    end,
}
