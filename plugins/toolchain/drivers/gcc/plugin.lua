-- GCC Compiler Driver Plugin (Red Line 4, Boundaries #9, #78).
-- Strictly uses `gcc`/`g++` from declared `ports/gcc--gnu` (ZERO host PATH fallback!).
-- Enforces GCC-safe `-fuse-ld=` (never passes absolute path) and `default_linkage = "shared"`.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local profileApi = scope:use("@profile")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local backingPort = tostring(facts.backing_port or "")
        local gccDep = backingPort ~= "" and scope:dep(backingPort) or nil
        local isWin = (util.path_sep() == ";")

        local function resolve_gcc_bin(candidates)
            if gccDep and type(gccDep.bin_map) == "table" then
                for _, name in ipairs(candidates) do
                    if gccDep.bin_map[name] and fs.isfile(gccDep.bin_map[name]) then
                        return gccDep.bin_map[name]
                    end
                end
            end
            if gccDep and gccDep.prefix then
                for _, name in ipairs(candidates) do
                    local exts = isWin and { ".exe", "" } or { "" }
                    for _, ext in ipairs(exts) do
                        local cand = util.join(gccDep.prefix, "bin", name .. ext)
                        if fs.isfile(cand) then return cand end
                    end
                end
            end
            return nil
        end

        local function compiler(kind)
            local cands = (kind == "cxx" or kind == "c++")
                and (facts.cxx_candidates or {})
                or  (facts.cc_candidates or {})
            local bin = resolve_gcc_bin(cands)
            if not bin then
                error("E_HOST_TOOL_FORBIDDEN: " .. tostring(cands[1] or kind) .. " missing from installed " .. backingPort)
            end
            return bin
        end

        local function linker()
            return resolve_gcc_bin(facts.linker_candidates or {})
        end

        -- GCC rejects absolute paths in `-fuse-ld=/abs/path`; omit unless bare name in scope PATH.
        local function linker_flags()
            return {}
        end

        local function bintool(name)
            return resolve_gcc_bin({ "gcc-" .. name, name })
        end

        local function build_type_flags(bt)
            local key = tostring(bt or "Release"):lower()
            local map = facts.build_type_flags or {}
            return util.deepcopy(map[key] or map.release or { "-O2", "-DNDEBUG" })
        end

        local function std_flag(lang, std)
            if not std or std == "" then return nil end
            local s = tostring(std)
            if s:match("^%-std=") then return s end
            if lang == "cxx" or lang == "c++" then return "-std=c++" .. s:gsub("^c%+%+", "") end
            return "-std=c" .. s:gsub("^c", "")
        end

        local function compile_flags(prof, opts)
            prof = prof or profileApi.compose(opts)
            local out = {}
            if opts and opts.sysroot and opts.sysroot ~= "" then
                out[#out + 1] = "--sysroot=" .. opts.sysroot
            end
            for _, fl in ipairs(prof.compiler_flags(opts) or {}) do out[#out + 1] = fl end
            return out
        end

        local function cxx_abi_flags(_, opts)
            if opts and opts.cxx11_abi == 0 then return { "-D_GLIBCXX_USE_CXX11_ABI=0" } end
            return {}
        end

        local function compile_shared_plugin(opts)
            local isCxx = (opts.lang == "cxx" or opts.std and tostring(opts.std):find("++", 1, true))
            local cc = compiler(isCxx and "cxx" or "cc")
            local prof = profileApi.compose(opts.profile)
            local cmd = { cc, "-shared", facts.pic_flag or "-fPIC", "-O2" }
            if opts.std then
                local sf = std_flag(isCxx and "cxx" or "cc", opts.std)
                if sf then cmd[#cmd + 1] = sf end
            end
            for _, fl in ipairs(compile_flags(prof, opts)) do cmd[#cmd + 1] = fl end
            for _, d in ipairs(opts.defines or {}) do cmd[#cmd + 1] = "-D" .. tostring(d) end
            for _, inc in ipairs(opts.includes or {}) do cmd[#cmd + 1] = "-I" .. tostring(inc) end
            for _, fl in ipairs(opts.cflags or {}) do cmd[#cmd + 1] = tostring(fl) end
            for _, src in ipairs(opts.sources or {}) do cmd[#cmd + 1] = tostring(src) end
            cmd[#cmd + 1] = "-o"; cmd[#cmd + 1] = tostring(opts.output)
            for _, ld in ipairs(opts.libdirs or {}) do cmd[#cmd + 1] = "-L" .. tostring(ld) end
            for _, rp in ipairs(opts.rpaths or {}) do cmd[#cmd + 1] = "-Wl,-rpath," .. tostring(rp) end
            for _, fl in ipairs(opts.ldflags or {}) do cmd[#cmd + 1] = tostring(fl) end
            for _, lib in ipairs(opts.libs or {}) do
                local s = tostring(lib)
                cmd[#cmd + 1] = (s:sub(1, 1) == "-" or s:find("/", 1, true)) and s or ("-l" .. s)
            end
            scope:exec(cmd, { log = opts.log, clean_env = true })
            return opts.output
        end

        local api = {
            name = "gcc",
            abi_family = "gcc",
            default_linkage = "shared",
            forced_stdlib = "libstdc++",
            facts = facts,
            compiler = compiler,
            linker = linker,
            linker_flags = linker_flags,
            bintool = bintool,
            build_type_flags = build_type_flags,
            pic_flag = function() return facts.pic_flag or "-fPIC" end,
            std_flag = std_flag,
            compile_flags = compile_flags,
            cxx_abi_flags = cxx_abi_flags,
            abi_link_flags = function() return {} end,
            compile_shared_plugin = compile_shared_plugin,
            compile = function(_, spec)
                local prof = profileApi.compose(spec.profile)
                local outPath = spec.output or util.join(spec.prefix, "lib", "gcpkg-plugins",
                    tostring(spec.name or "plugin"):gsub("[^%w_%-]", "_") .. (prof.shared_ext or ".so"))
                fs.mkdirs(util.dirname(outPath))
                compile_shared_plugin(util.merge(spec, { output = outPath }))
                return { path = outPath, symbol = spec.symbol or spec.entry, abi_mode = spec.abi_mode or "gcpkg_vtable" }
            end,
        }
        return {
            api = api,
            services = {
                c_driver = { gcc = { name = "gcc", impl = api, priority = 20 } },
                native_plugin_builder = { gcc = { name = "gcc", impl = api, priority = 20 } },
            },
        }
    end,
}
