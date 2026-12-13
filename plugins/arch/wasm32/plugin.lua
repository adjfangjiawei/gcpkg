-- WebAssembly 32-bit Architecture Factor Plugin (Boundaries #64, #65, #68).
-- Validates wasm32 MVP / bulk-memory / simd128 feature levels and audits `.wasm` modules.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local wasmFmt = scope:use("plugins/binfmt/wasm")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local ranks = facts.isa_ranks or {}

        local function isa_rank(lvl)
            return tonumber(ranks[tostring(lvl or "mvp"):lower()]) or 1
        end

        local function isa_compatible(reqLvl, _, hostLvl)
            local rl, hl = tostring(reqLvl or "mvp"):lower(), tostring(hostLvl or "mvp"):lower()
            if isa_rank(rl) > isa_rank(hl) then
                return false, "wasm32 module requires " .. rl .. " > runtime " .. hl
            end
            return true, nil
        end

        local function compiler_flags(isa)
            local out = {}
            local l = tostring(isa or "mvp"):lower()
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
            return true
        end

        local axis = {
            name = "arch",
            priority = 20,
            probe_host = function(_, opts)
                opts = opts or {}
                return {
                    arch = "wasm32",
                    family = "wasm",
                    bits = 32,
                    endian = "little",
                    abi = "wasm32",
                    isa = opts.isa or "mvp",
                }
            end,
            inspect_artifact = function(_, prefix)
                local mods = wasmFmt.scan_prefix(prefix)
                return { arch = "wasm32", wasm_module_count = #mods }
            end,
            slot_key_part = function(f)
                return "wasm32-" .. tostring((f and f.isa) or "mvp"):lower()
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
