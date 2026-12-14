-- Windows MSVC (`cl.exe` / `link.exe` / `lib.exe`) Compiler Driver Plugin (Red Line 4).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local backingPort = tostring(facts.backing_port or "")
        local sdkPort = tostring(facts.sdk_port or "")
        local msvcDep = backingPort ~= "" and scope:dep(backingPort) or nil
        local sdkDep = sdkPort ~= "" and scope:dep(sdkPort) or nil

        local function resolve_bin(dep, name)
            if dep and type(dep.bin_map) == "table" and dep.bin_map[name] then return dep.bin_map[name] end
            if dep and dep.prefix then
                for _, ext in ipairs({ ".exe", "" }) do
                    local cand = util.join(dep.prefix, "bin", name .. ext)
                    if fs.isfile(cand) then return cand end
                end
            end
            return nil
        end

        local function compiler()
            local cands = facts.cc_candidates or {}
            local cl = cands[1] and resolve_bin(msvcDep, cands[1]) or nil
            if not cl then error("E_HOST_TOOL_FORBIDDEN: cl.exe missing from installed " .. backingPort) end
            return cl
        end

        local function linker()
            local cands = facts.linker_candidates or {}
            return cands[1] and resolve_bin(msvcDep, cands[1]) or nil
        end

        local function bintool(name)
            local mapped = (facts.bintool_map or {})[name] or name
            return resolve_bin(msvcDep, mapped) or resolve_bin(sdkDep, mapped)
        end

        local function sdk_env()
            local incs, libs = {}, {}
            for _, dep in ipairs({ msvcDep, sdkDep }) do
                if dep then
                    for _, d in ipairs(dep.includes or {}) do incs[#incs + 1] = d end
                    for _, d in ipairs(dep.libdirs or {}) do libs[#libs + 1] = d end
                end
            end
            return {
                INCLUDE = table.concat(util.uniq(incs), ";"),
                LIB = table.concat(util.uniq(libs), ";"),
            }
        end

        local function std_flag(lang, std)
            if not std or std == "" then return nil end
            local s = tostring(std)
            if s:match("^/std:") then return s end
            if lang == "cxx" or lang == "c++" then return "/std:c++" .. s:gsub("^c%+%+", "") end
            return "/std:c" .. s:gsub("^c", "")
        end

        local function compile_shared_plugin(opts)
            local cl = compiler()
            local cmd = { cl, "/nologo", "/LD", "/O2", "/EHsc", (opts.crt_linkage == "MT") and "/MT" or "/MD" }
            if opts.std then
                local sf = std_flag(opts.lang or "cxx", opts.std)
                if sf then cmd[#cmd + 1] = sf end
            end
            for _, d in ipairs(opts.defines or {}) do cmd[#cmd + 1] = "/D" .. tostring(d) end
            for _, inc in ipairs(opts.includes or {}) do cmd[#cmd + 1] = "/I" .. tostring(inc) end
            for _, src in ipairs(opts.sources or {}) do cmd[#cmd + 1] = tostring(src) end
            cmd[#cmd + 1] = "/Fe:" .. tostring(opts.output)
            cmd[#cmd + 1] = "/link"
            for _, ld in ipairs(opts.libdirs or {}) do cmd[#cmd + 1] = "/LIBPATH:" .. tostring(ld) end
            for _, lib in ipairs(opts.libs or {}) do
                local s = tostring(lib)
                cmd[#cmd + 1] = s:match("%.lib$") and s or (s .. ".lib")
            end
            scope:exec(cmd, { env = sdk_env(), log = opts.log, clean_env = true })
            return opts.output
        end

        local api = {
            name = "msvc",
            abi_family = "msvc",
            default_linkage = "static",
            forced_stdlib = "msvc-stl",
            facts = facts,
            compiler = compiler,
            linker = linker,
            linker_flags = function() return {} end,
            bintool = bintool,
            extra_env = sdk_env,
            build_type_flags = function(bt)
                local map = facts.build_type_flags or {}
                return util.deepcopy(map[tostring(bt or "Release"):lower()] or map.release or { "/O2", "/DNDEBUG" })
            end,
            pic_flag = function() return "" end,
            std_flag = std_flag,
            compile_flags = function() return { "/nologo" } end,
            cxx_abi_flags = function(_, opts) return { (opts and opts.crt_linkage == "MT") and "/MT" or "/MD" } end,
            abi_link_flags = function() return {} end,
            compile_shared_plugin = compile_shared_plugin,
            compile = function(_, spec)
                local outPath = spec.output or util.join(spec.prefix, "lib", "gcpkg-plugins",
                    tostring(spec.name or "plugin"):gsub("[^%w_%-]", "_") .. ".dll")
                fs.mkdirs(util.dirname(outPath))
                compile_shared_plugin(util.merge(spec, { output = outPath }))
                return { path = outPath, symbol = spec.symbol or spec.entry, abi_mode = spec.abi_mode or "gcpkg_vtable" }
            end,
        }
        return {
            api = api,
            services = {
                c_driver = { msvc = { name = "msvc", impl = api, priority = 15 } },
                native_plugin_builder = { msvc = { name = "msvc", impl = api, priority = 15 } },
            },
        }
    end,
}
