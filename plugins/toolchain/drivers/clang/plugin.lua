-- Clang / LLVM + LLD Compiler Driver Plugin (Red Line 4, Boundaries #31, #76, #78).
-- Pure adapter: strictly resolves `clang`/`clang++`/`ld.lld`/`llvm-*` from declared
-- `ports/llvm-project` (ZERO host PATH scanning, ZERO `/usr/lib/llvm-*` probing!).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local profileApi = scope:use("@profile")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}
        local backingPort = tostring(facts.backing_port or "")
        local llvmDep = backingPort ~= "" and scope:dep(backingPort) or nil
        local isWin = (util.path_sep() == ";")

        local function resolve_llvm_bin(candidates)
            if llvmDep and type(llvmDep.bin_map) == "table" then
                for _, name in ipairs(candidates) do
                    if llvmDep.bin_map[name] and fs.isfile(llvmDep.bin_map[name]) then
                        return llvmDep.bin_map[name]
                    end
                end
            end
            if llvmDep and llvmDep.prefix then
                for _, name in ipairs(candidates) do
                    local exts = isWin and { ".exe", ".cmd", "" } or { "" }
                    for _, ext in ipairs(exts) do
                        local cand = util.join(llvmDep.prefix, "bin", name .. ext)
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
            local bin = resolve_llvm_bin(cands)
            if not bin then
                error("E_HOST_TOOL_FORBIDDEN: " .. tostring(cands[1] or kind) .. " missing from installed " .. backingPort)
            end
            return bin
        end

        local function linker()
            return resolve_llvm_bin(facts.linker_candidates or {})
        end

        -- Driver link-stage flags (never passed to `-c` compile-only invocations!).
        local function linker_flags()
            local ld = linker()
            if not ld then return {} end
            local cc = compiler("cc")
            if util.dirname(cc) == util.dirname(ld) and util.basename(ld):lower():gsub("%.exe$", "") == "ld.lld" then
                return { "-fuse-ld=lld" }
            end
            return { "-fuse-ld=" .. ld }
        end

        local function bintool(name)
            local mapped = (facts.bintool_map or {})[name] or name
            return resolve_llvm_bin({ mapped, name })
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
            if lang == "cxx" or lang == "c++" then
                return "-std=c++" .. s:gsub("^c%+%+", "")
            end
            return "-std=c" .. s:gsub("^c", "")
        end

        local function compile_flags(prof, opts)
            prof = prof or profileApi.compose(opts)
            local out = {}
            if opts and opts.cross and prof.llvm_triple then
                out[#out + 1] = "--target=" .. prof.llvm_triple
            end
            if opts and opts.sysroot and opts.sysroot ~= "" then
                out[#out + 1] = "--sysroot=" .. opts.sysroot
            end
            for _, fl in ipairs(prof.compiler_flags(opts) or {}) do
                out[#out + 1] = fl
            end
            return out
        end

        local function cxx_abi_flags(prof, opts)
            prof = prof or profileApi.compose(opts)
            return prof.cxx_flags(opts) or {}
        end

        local function abi_link_flags(prof, opts)
            prof = prof or profileApi.compose(opts)
            if prof.link_flags then
                local fl = prof.link_flags(opts)
                if type(fl) == "table" and #fl > 0 then return fl end
            end
            if prof.stdlib == "libc++" then
                return { "-stdlib=libc++" }
            end
            return {}
        end

        -- Native `.so`/`.dylib`/`.dll` plugin compiler service (invoked by `lua/gcpkg/plugins.lua:compile`).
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
            if isCxx then
                for _, fl in ipairs(cxx_abi_flags(prof, opts)) do cmd[#cmd + 1] = fl end
            end
            for _, d in ipairs(opts.defines or {}) do cmd[#cmd + 1] = "-D" .. tostring(d) end
            for _, inc in ipairs(opts.includes or {}) do cmd[#cmd + 1] = "-I" .. tostring(inc) end
            for _, fl in ipairs(opts.cflags or {}) do cmd[#cmd + 1] = tostring(fl) end
            for _, src in ipairs(opts.sources or {}) do cmd[#cmd + 1] = tostring(src) end
            for _, obj in ipairs(opts.objects or {}) do cmd[#cmd + 1] = tostring(obj) end
            cmd[#cmd + 1] = "-o"
            cmd[#cmd + 1] = tostring(opts.output)
            for _, fl in ipairs(linker_flags()) do cmd[#cmd + 1] = fl end
            if isCxx then
                for _, fl in ipairs(abi_link_flags(prof, opts)) do cmd[#cmd + 1] = fl end
            end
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

        local function compile_native_adapter(_, spec)
            local prof = profileApi.compose(spec.profile)
            local outPath = spec.output
            if not outPath or outPath == "" then
                local dir = util.join(spec.prefix, "lib", "gcpkg-plugins")
                fs.mkdirs(dir)
                outPath = util.join(dir, tostring(spec.name or "plugin"):gsub("[^%w_%-]", "_") .. (prof.shared_ext or ".so"))
            else
                fs.mkdirs(util.dirname(outPath))
            end
            local rpaths = util.deepcopy(spec.rpaths or {})
            if prof.rpath_style == "origin" then rpaths[#rpaths + 1] = "$ORIGIN"
            elseif prof.rpath_style == "loader_path" then rpaths[#rpaths + 1] = "@loader_path" end
            compile_shared_plugin(util.merge(spec, { output = outPath, rpaths = util.uniq(rpaths) }))
            return { path = outPath, symbol = spec.symbol or spec.entry, abi_mode = spec.abi_mode or "gcpkg_vtable" }
        end

        local api = {
            name = "clang",
            abi_family = "clang",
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
            abi_link_flags = abi_link_flags,
            compile_shared_plugin = compile_shared_plugin,
            compile = compile_native_adapter,
        }
        return {
            api = api,
            services = {
                c_driver = { clang = { name = "clang", impl = api, priority = 10 } },
                native_plugin_builder = { clang = { name = "clang", impl = api, priority = 10 } },
            },
        }
    end,
}
