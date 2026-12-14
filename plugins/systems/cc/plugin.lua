-- Direct C/C++ Compile, Archive, Shared-Library & Link Plugin (Boundaries #32, #48, #49).
-- Architectural guarantees:
--   - Resolves compiler, archiver (`ar`), and linker flags strictly via `plugins/toolchain/c-toolchain`.
--   - ZERO bare `ninja`, `xargs`, `sh`, or host `/usr/bin` calls!
--   - Used by Stage-0/L1 lightweight atomic builds (`pkgconf`, `wayland`, `libffi`, etc.)
--     that need ZERO CMake/Autotools/Meson/Make bootstrap dependencies.
local util = require("gcpkg.util")

local function collect_compile_tail(o)
    local out = {}
    for _, f in ipairs(o.flags or {}) do out[#out + 1] = tostring(f) end
    for _, d in ipairs(o.defines or {}) do out[#out + 1] = "-D" .. tostring(d) end
    for _, i in ipairs(o.includes or {}) do out[#out + 1] = "-I" .. tostring(i) end
    return out
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local tc = scope:use("plugins/toolchain/c-toolchain")

        local function compile(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local record = o.record or function() end
            local cwd = o.cwd or fs.cwd()
            local outdir = o.outdir or util.join(o.build_dir or cwd, "obj")
            fs.mkdirs(outdir)

            local prof = o.profile or tc.target_profile(o)
            local isCxx = (o.cxx == true)
            local compiler = o.compiler or tc.compiler(isCxx and "cxx" or "cc")
            local tcFlags = tc.compile_flags(prof, o)
            local cxxAbi = isCxx and tc.cxx_abi_flags(prof, o) or {}
            local tail = collect_compile_tail(o)

            local objects = {}
            local seenStem = {}
            for idx, src in ipairs(o.sources or {}) do
                local absSrc = util.isabs(src) and src or util.join(cwd, src)
                local stem = util.stem(absSrc)
                local objName
                if not seenStem[stem] then
                    seenStem[stem] = true
                    objName = stem .. ".o"
                else
                    objName = string.format("%s_%d.o", stem, idx)
                end
                local obj = util.join(outdir, objName)
                local cmd = { compiler }
                if o.std and o.std ~= "" and tc.driver and type(tc.driver.std_flag) == "function" then
                    local sf = tc.driver.std_flag(isCxx and "cxx" or "c", o.std)
                    if sf and sf ~= "" then cmd[#cmd + 1] = sf end
                end
                for _, f in ipairs(tcFlags) do cmd[#cmd + 1] = f end
                for _, f in ipairs(cxxAbi) do
                    local dup = false
                    for _, tf in ipairs(tail) do if tf == f then dup = true; break end end
                    if not dup then cmd[#cmd + 1] = f end
                end
                if o.pic == true then cmd[#cmd + 1] = "-fPIC" end
                cmd[#cmd + 1] = "-c"
                cmd[#cmd + 1] = absSrc
                cmd[#cmd + 1] = "-o"
                cmd[#cmd + 1] = obj
                for _, a in ipairs(tail) do cmd[#cmd + 1] = a end

                record({
                    directory = cwd,
                    file = absSrc,
                    arguments = cmd,
                    output = obj,
                    tag = o.tag or "cc",
                })
                exec(cmd, { cwd = cwd, env = o.env, log = o.log })
                objects[#objects + 1] = obj
            end
            return objects
        end

        local function archive(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local cwd = o.cwd or fs.cwd()
            local output = util.isabs(o.output) and o.output or util.join(cwd, o.output)
            fs.mkdirs(util.dirname(output))
            if fs.isfile(output) then fs.rm(output) end

            local ar = o.ar or tc.bintool("ar")
            if not ar or ar == "" then
                error("E_HOST_TOOL_FORBIDDEN: archiver (ar) not available from active @c-driver")
            end
            local cmd = { ar, "rcs", output }
            for _, obj in ipairs(o.objects or {}) do cmd[#cmd + 1] = obj end
            exec(cmd, { cwd = cwd, env = o.env, log = o.log })
            return output
        end

        local function link(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local cwd = o.cwd or fs.cwd()
            local prof = o.profile or tc.target_profile(o)
            local isCxx = (o.cxx == true)
            local compiler = o.compiler or tc.compiler(isCxx and "cxx" or "cc")
            local output = util.isabs(o.output) and o.output or util.join(cwd, o.output)
            fs.mkdirs(util.dirname(output))

            local cmd = { compiler }
            for _, f in ipairs(tc.compile_flags(prof, o)) do cmd[#cmd + 1] = f end
            if o.shared == true then
                cmd[#cmd + 1] = "-shared"
                if o.soname and o.soname ~= "" then
                    if prof.os == "macos" then
                        cmd[#cmd + 1] = "-Wl,-install_name,@rpath/" .. tostring(o.soname)
                    elseif prof.os ~= "windows" then
                        cmd[#cmd + 1] = "-Wl,-soname," .. tostring(o.soname)
                    end
                end
            end
            if isCxx then
                for _, f in ipairs(tc.abi_link_flags(prof, o)) do cmd[#cmd + 1] = f end
            end
            local hasFuseLd = false
            for _, list in ipairs({ o.flags or {}, o.link_flags or {} }) do
                for _, f in ipairs(list) do
                    if tostring(f):find("-fuse-ld=", 1, true) then hasFuseLd = true; break end
                end
                if hasFuseLd then break end
            end
            if not hasFuseLd then
                for _, f in ipairs(tc.linker_flags()) do cmd[#cmd + 1] = f end
            end
            for _, obj in ipairs(o.objects or {}) do cmd[#cmd + 1] = obj end
            cmd[#cmd + 1] = "-o"
            cmd[#cmd + 1] = output
            for _, d in ipairs(o.libdirs or {}) do
                cmd[#cmd + 1] = "-L" .. tostring(d)
            end
            for _, rp in ipairs(o.rpaths or {}) do
                if prof.rpath_flags then
                    for _, rf in ipairs(prof.rpath_flags(rp)) do cmd[#cmd + 1] = rf end
                elseif prof.os ~= "windows" then
                    cmd[#cmd + 1] = "-Wl,-rpath," .. tostring(rp)
                end
            end
            for _, f in ipairs(o.flags or {}) do cmd[#cmd + 1] = tostring(f) end
            for _, lib in ipairs(o.libs or {}) do
                local s = tostring(lib)
                if s:sub(1, 1) == "-" or s:sub(1, 1) == "/" or s:match("%.a$") or s:match("%.so")
                    or s:match("%.dylib$") or s:match("%.lib$") then
                    cmd[#cmd + 1] = s
                else
                    cmd[#cmd + 1] = "-l" .. s
                end
            end
            for _, lf in ipairs(o.link_flags or {}) do cmd[#cmd + 1] = tostring(lf) end
            exec(cmd, { cwd = cwd, env = o.env, log = o.log })
            return output
        end

        local function static_lib(o)
            local objects = compile(o)
            return archive(util.merge(o, { objects = objects }))
        end

        local function shared_lib(o)
            local objects = compile(util.merge(o, { pic = true }))
            return link(util.merge(o, { objects = objects, shared = true }))
        end

        local function executable(o)
            local objects = compile(o)
            return link(util.merge(o, { objects = objects }))
        end

        local function all(o)
            o = o or {}
            if o.kind == "static" then
                local lib = static_lib(o)
                return { libdirs = { util.dirname(lib) } }
            elseif o.kind == "shared" then
                local lib = shared_lib(o)
                return { libdirs = { util.dirname(lib) } }
            elseif o.output then
                local bin = executable(o)
                return { binaries = { util.dirname(bin) } }
            end
            compile(o)
            return {}
        end

        local function run_recipe(spec, ctx, _)
            local cfg = spec.cc or {}
            return all({
                sources = type(cfg.sources) == "function" and cfg.sources(ctx) or cfg.sources or {},
                includes = type(cfg.includes) == "function" and cfg.includes(ctx) or cfg.includes or {},
                defines = type(cfg.defines) == "function" and cfg.defines(ctx) or cfg.defines or {},
                flags = type(cfg.flags) == "function" and cfg.flags(ctx) or cfg.flags or {},
                libdirs = type(cfg.libdirs) == "function" and cfg.libdirs(ctx) or cfg.libdirs or {},
                libs = type(cfg.libs) == "function" and cfg.libs(ctx) or cfg.libs or {},
                rpaths = cfg.rpaths,
                cxx = cfg.cxx,
                pic = cfg.pic,
                kind = cfg.kind,
                soname = cfg.soname,
                output = type(cfg.output) == "function" and cfg.output(ctx) or cfg.output,
                cwd = cfg.source and util.join(ctx.src, cfg.source) or ctx.src,
                build_dir = ctx.build_dir,
                exec = ctx.exec,
                env = ctx.env,
                log = ctx.log,
                profile = ctx.target_facts and tc.target_profile(ctx.target_facts) or nil,
            })
        end

        local api = {
            name = "cc",
            priority = 5,
            compile = compile,
            archive = archive,
            link = link,
            static_lib = static_lib,
            shared_lib = shared_lib,
            executable = executable,
            all = all,
            run_recipe = run_recipe,
        }
        return {
            api = api,
            services = {
                build_systems = {
                    cc = { name = "cc", impl = api, priority = 5 },
                },
            },
            modules = {
                ["gcpkg.build.cc"] = api,
            },
        }
    end,
}
