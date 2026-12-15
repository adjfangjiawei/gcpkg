-- Declarative Port Recipe Plugin (`plugins/recipe`) (Boundaries #2, #41, #48, #49, #67, #78).
-- Architectural guarantees:
--   - Dispatches concrete build systems STRICTLY via `ctx.use("plugins/systems/" .. kind)`
--     (ZERO scanning of uninstalled source trees, ZERO `direct = true`!).
--   - Dispatches non-source modes (`external`, `apt`, `dnf`, `brew`, ...) STRICTLY via the
--     mode's declared channel plugin in `ctx`'s scope (ZERO bare `/usr/include` export!).
--   - Bundles `atomic` toolbox (layered `platform_macros.yaml`, `render_config_h`,
--     pure relative `write_cmake_config` with `IMPORTED_SONAME`, relocatable `write_pc`)
--     and `options` helpers.
local util = require("gcpkg.util")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local optionsMod = load_local("options.lua")
        local atomicFactory = load_local("atomic.lua")
        local helpersFactory = load_local("helpers.lua")
        local helpersMod = helpersFactory(scope)
        local _tc, _acquire, _textReloc, _atomic
        local function get_tc()
            if not _tc and scope:has("plugins/toolchain/c-toolchain") then
                _tc = scope:use("plugins/toolchain/c-toolchain")
            end
            return _tc
        end
        local function get_acquire()
            if not _acquire and scope:has("plugins/acquire/source-acquire") then
                _acquire = scope:use("plugins/acquire/source-acquire")
            end
            return _acquire
        end
        local function get_text_reloc()
            if not _textReloc and scope:has("plugins/relocate/text") then
                _textReloc = scope:use("plugins/relocate/text")
            end
            return _textReloc
        end
        local function get_atomic()
            if not _atomic then
                _atomic = atomicFactory(scope, get_tc())
            end
            return _atomic
        end
        local tc = get_tc()
        local acquire = get_acquire()
        local textReloc = get_text_reloc()
        local atomic = get_atomic()

        local function copy_tree(src, dst)
            if fs.isdir(src) then
                fs.mkdirs(dst)
                for _, name in ipairs(fs.listdir(src) or {}) do
                    copy_tree(util.join(src, name), util.join(dst, name))
                end
            elseif fs.isfile(src) then
                fs.mkdirs(util.dirname(dst))
                fs.copy(src, dst)
            end
        end

        local function auto_lib_dir(ctx)
            for _, name in ipairs({ "lib64", "lib" }) do
                local p = util.join(ctx.prefix, name)
                if fs.isdir(p) then return p end
            end
            return util.join(ctx.prefix, "lib")
        end

        local function expand(ctx, list)
            local out = {}
            for _, item in ipairs(list or {}) do
                if type(item) == "function" then
                    local value = item(ctx)
                    if type(value) == "table" then
                        for _, v in ipairs(value) do out[#out + 1] = tostring(v) end
                    elseif value then
                        out[#out + 1] = tostring(value)
                    end
                else
                    local safePrefix = tostring(ctx.prefix):gsub("%%", "%%%%")
                    local safeLibdir = tostring(auto_lib_dir(ctx)):gsub("%%", "%%%%")
                    out[#out + 1] = tostring(item):gsub("@PREFIX@", safePrefix):gsub("@LIBDIR@", safeLibdir)
                end
            end
            return out
        end

        local function dependency_prefixes(ctx)
            local out = {}
            local list = (type(ctx.deps) == "function") and ctx.deps() or (ctx.all_dependencies or {})
            for _, m in ipairs(list) do
                if m.prefix then out[#out + 1] = m.prefix end
            end
            return util.uniq(out)
        end

        local function with_build_type_env(env, bt, pic)
            local extra = {}
            if bt then
                local l = tostring(bt):lower()
                if l == "debug" then extra[#extra + 1] = "-O0 -g"
                elseif l == "relwithdebinfo" then extra[#extra + 1] = "-O2 -g"
                elseif l == "minsizerel" then extra[#extra + 1] = "-Os"
                else extra[#extra + 1] = "-O2" end
            end
            if pic == true then extra[#extra + 1] = "-fPIC" end
            if #extra == 0 then return env end
            local add = table.concat(extra, " ")
            local out = util.deepcopy(env or {})
            for _, k in ipairs({ "CFLAGS", "CXXFLAGS" }) do
                local cur = util.trim(out[k] or "")
                out[k] = cur ~= "" and (cur .. " " .. add) or add
            end
            return out
        end

        local function detect_build_system(srcDir, scopeOrCtx)
            local best, bestPrio = nil, 999999
            local systems = nil
            if type(scopeOrCtx) == "table" then
                if type(scopeOrCtx.use_all) == "function" then
                    local ok, list = pcall(function() return scopeOrCtx:use_all("@build-system") end)
                    if ok and type(list) == "table" then
                        systems = list
                    else
                        local ok2, list2 = pcall(scopeOrCtx.use_all, "@build-system")
                        if ok2 and type(list2) == "table" then systems = list2 end
                    end
                end
            end
            for _, impl in ipairs(systems or {}) do
                local actual = (type(impl) == "table" and impl.api) or impl
                if type(actual) == "table" and type(actual.markers) == "table" then
                    for _, mk in ipairs(actual.markers) do
                        if fs.isfile(util.join(srcDir, mk)) and (actual.priority or 100) < bestPrio then
                            best, bestPrio = actual, (actual.priority or 100)
                            break
                        end
                    end
                end
            end
            return best
        end

        local function resolve_build_system(ctx, kind)
            if kind == "auto" then
                local srcDir = ctx.src or ctx.src_dir
                local best = detect_build_system(srcDir, ctx)
                if not best then
                    error("E_PLUGIN_NOT_INSTALLED: no installed build-system plugin matches source directory " .. tostring(srcDir))
                end
                return best
            end
            local ok, mod = pcall(ctx.use, "plugins/systems/" .. tostring(kind))
            if ok and mod then return mod end
            local svc = ctx.service and ctx.service("build_systems", tostring(kind)) or nil
            if svc then return svc end
            error("E_UNDECLARED_PLUGIN_DEPENDENCY: build system '" .. tostring(kind) ..
                  "' is not declared in build_dependencies (add 'plugins/systems/" .. tostring(kind) .. "')")
        end

        local function make_ctx_scope(ctx)
            return {
                has = function(_, cap) return ctx.has and ctx.has(cap) or false end,
                use = function(_, cap) return ctx.use(cap) end,
                service = function(_, cat, name) return ctx.service and ctx.service(cat, name) or nil end,
                collect = function(_, ev, ...) return ctx.hooks and ctx.hooks(ev, ...) or {} end,
            }
        end

        local function run_non_source_mode(spec, ctx)
            local mode = ctx.mode or "source"
            if mode == "source" or mode == "builtin" then return nil end
            local modeSpec = ctx.mode_def or (ctx.meta and ctx.meta.modes and ctx.meta.modes[mode]) or nil
            -- Check explicit `modeSpec.channel.provider` FIRST so `modes.external.channel.provider`
            -- (e.g. `plugins/channels/pkgconfig`) is honored rather than hardcoded to `channels/external`!
            if modeSpec and type(modeSpec.channel) == "table" and modeSpec.channel.provider then
                local ch = ctx.use(modeSpec.channel.provider)
                local installFn = ch.install or ch.install_pkg
                return installFn(ctx, modeSpec.channel, { version_range = ctx.doc and ctx.doc.version_range })
            end
            if mode == "external" then
                local ext = ctx.use("plugins/channels/external")
                local probe = (modeSpec and modeSpec.probe) or spec.external_probe or {}
                return ext.bind_external(ctx, probe)
            end
            if mode == "binary" then
                local srcSpec = (modeSpec and modeSpec.source) or spec.binary_source
                if not srcSpec then
                    error("mode=binary requires `modes.binary.source` in features.yaml for " .. tostring(ctx.name))
                end
                local acq = (ctx.has and ctx.has("plugins/acquire/source-acquire") and ctx.use("plugins/acquire/source-acquire"))
                    or get_acquire()
                    or ctx.use("plugins/acquire/source-acquire")
                local dest = acq.prepare(srcSpec, ctx.prefix, {
                    scope = make_ctx_scope(ctx),
                    fs = ctx.fs,
                    cache_dir = ctx.cache_dir,
                    port_dir = ctx.port_dir,
                    log = ctx.log,
                    offline = ctx.offline,
                    frozen = ctx.frozen,
                    version = ctx.version,
                    default_version = ctx.doc and ctx.doc.version,
                    url_template = (ctx.doc and ctx.doc.raw and ctx.doc.raw.url_template) or (ctx.meta and ctx.meta.url_template),
                })
                local bins = fs.isdir(util.join(dest, "bin")) and { util.join(dest, "bin") } or {}
                local incs = fs.isdir(util.join(dest, "include")) and { util.join(dest, "include") } or {}
                local libs = fs.isdir(util.join(dest, "lib")) and { util.join(dest, "lib") } or {}
                return { binaries = bins, includes = incs, libdirs = libs }
            end
            return nil
        end

        local function source_opts_for(ctx)
            return {
                scope = make_ctx_scope(ctx),
                fs = ctx.fs,
                cache_dir = ctx.cache_dir,
                port_dir = ctx.port_dir,
                log = ctx.log,
                offline = ctx.offline,
                frozen = ctx.frozen,
                version = ctx.version,
                default_version = ctx.doc and ctx.doc.version,
                url_template = (ctx.doc and ctx.doc.raw and ctx.doc.raw.url_template)
                    or (ctx.meta and ctx.meta.url_template),
            }
        end

        local function resolve_recipe_inputs(spec, ctx)
            local mode = ctx.mode or "source"
            if mode ~= "source" and mode ~= "binary" then return nil end
            local srcSpec = (ctx.mode_def and ctx.mode_def.source)
                or (ctx.meta and ctx.meta.modes and ctx.meta.modes[mode] and ctx.meta.modes[mode].source)
                or spec.source
            if type(srcSpec) ~= "table" then return nil end
            local acq = (ctx.has and ctx.has("plugins/acquire/source-acquire") and ctx.use("plugins/acquire/source-acquire"))
                or get_acquire()
            if acq and type(acq.resolve_inputs) == "function" then
                return acq.resolve_inputs(srcSpec, source_opts_for(ctx))
            end
            return nil
        end

        local function prepare_source(spec, ctx)
            local modeSrc = (ctx.mode_def and ctx.mode_def.source)
                or (ctx.meta and ctx.meta.modes and ctx.meta.modes.source and ctx.meta.modes.source.source)
                or nil
            local srcSpec = nil
            if type(modeSrc) == "table" and type(spec.source) == "table" then
                srcSpec = util.merge(modeSrc, spec.source)
            else
                srcSpec = spec.source or modeSrc
            end
            if srcSpec and (not ctx.src or not fs.isdir(ctx.src)) then
                local acq = (ctx.has and ctx.has("plugins/acquire/source-acquire") and ctx.use("plugins/acquire/source-acquire"))
                    or get_acquire()
                    or ctx.use("plugins/acquire/source-acquire")
                local srcDir, srcMeta = acq.prepare(srcSpec, ctx.src_dir or ctx.build_dir, source_opts_for(ctx))
                ctx.src = srcDir
                ctx.source_meta = srcMeta
            elseif not ctx.src then
                ctx.src = ctx.src_dir
            end
            return ctx.src
        end

        local function run_kind(kind, spec, ctx, featureArgs)
            local opt = ctx.options or {}
            local af = ctx.active_features or {}
            local linkage = opt.linkage
                or (ctx.override and ctx.override.linkage)
                or (af.shared and "shared")
                or (af.static and "static")
                or "static"
            local buildType = opt.build_type
                or (ctx.override and ctx.override.build_type)
                or "Release"

            -- Enforce declared `version_range: "min..max"` before building (AC-116).
            local vr = (ctx.doc and ctx.doc.version_range) or (ctx.meta and ctx.meta.version_range)
            if type(vr) == "string" and vr ~= "" and ctx.version then
                local lo, hi = vr:match("^%s*([^%.]+%.[^%.]+%.?[^%.]*)%.%.([^%.]+%.[^%.]+%.?[^%.]*)%s*$")
                if lo and hi and atomic and atomic.check_version_range then
                    atomic.check_version_range(ctx.port_id or ctx.name or "port", ctx.version, lo, hi)
                end
            end

            -- Ensure source is fetched & extracted into `ctx.src_dir` when `source` exists.
            prepare_source(spec, ctx)

            -- Inject hermetic C/C++ toolchain env while preserving activated PATH & merging PKG_CONFIG_PATH!
            local activeTc = tc or (ctx.has and ctx.has("plugins/toolchain/c-toolchain") and ctx.use("plugins/toolchain/c-toolchain"))
            if activeTc then
                local tcEnv = activeTc.build_env(ctx)
                local prevPath = ctx.env and ctx.env.PATH
                local prevPc = ctx.env and ctx.env.PKG_CONFIG_PATH
                local sep = util.path_sep()
                ctx.env = util.merge(ctx.env or {}, tcEnv)
                if prevPath and prevPath ~= "" and tcEnv.PATH and tcEnv.PATH ~= "" then
                    ctx.env.PATH = table.concat(util.uniq(util.concat(
                        util.split_path_list(tcEnv.PATH),
                        util.split_path_list(prevPath)
                    )), sep)
                elseif prevPath and prevPath ~= "" then
                    ctx.env.PATH = prevPath
                end
                if prevPc and prevPc ~= "" and tcEnv.PKG_CONFIG_PATH and tcEnv.PKG_CONFIG_PATH ~= "" then
                    ctx.env.PKG_CONFIG_PATH = tcEnv.PKG_CONFIG_PATH .. sep .. prevPc
                elseif prevPc and prevPc ~= "" then
                    ctx.env.PKG_CONFIG_PATH = prevPc
                end
            end

            local impl = resolve_build_system(ctx, kind)
            local h = {
                feature_args = featureArgs or {},
                linkage = linkage,
                build_type = buildType,
                options = optionsMod,
                apply_args = optionsMod.apply_args,
                dependency_prefixes = dependency_prefixes,
                with_build_type_env = with_build_type_env,
            }
            if type(impl.run_recipe) == "function" then
                return impl.run_recipe(spec, ctx, h)
            end
            local cfg = spec[kind] or {}
            local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                or (cfg.source and (util.isabs(cfg.source) and cfg.source or util.join(ctx.src, cfg.source)) or ctx.src)
            local rawArgs = util.concat(util.deepcopy(cfg.args or {}), featureArgs or {})
            return impl.all(util.merge(cfg, {
                name = spec.name or ctx.name,
                src = srcDir,
                build_dir = ctx.build_dir,
                prefix = ctx.prefix,
                exec = ctx.exec,
                log = ctx.log,
                jobs = opt.jobs or cfg.jobs or ctx.jobs,
                env = ctx.env,
                args = optionsMod.apply_args(rawArgs, opt),
                build_type = buildType,
                linkage = linkage,
            }))
        end

        local function define(spec)
            spec = spec or {}
            local kind = spec.kind or "auto"
            local function run_build(ctx)
                local nonSource = run_non_source_mode(spec, ctx)
                if nonSource then return nonSource end
                if type(spec.build) == "function" then return spec.build(ctx) end

                local featureArgs = (type(ctx.feature_args) == "function") and ctx.feature_args() or (ctx.args or {})
                prepare_source(spec, ctx)
                if spec.pre_build then spec.pre_build(ctx) end
                local result = run_kind(kind, spec, ctx, featureArgs) or {}
                if spec.post_install and not (ctx.options and ctx.options.skip_post_install) then
                    spec.post_install(ctx)
                end

                local expSpec = type(spec.exports) == "function" and spec.exports(ctx) or (spec.exports or {})
                local out = {
                    includes = expand(ctx, expSpec.includes),
                    libdirs = expand(ctx, expSpec.libdirs),
                    libs = expand(ctx, expSpec.libs),
                    defines = expand(ctx, expSpec.defines),
                    link_flags = expand(ctx, expSpec.link_flags),
                    binaries = expand(ctx, expSpec.binaries),
                    compdb_files = util.concat(result.compdb_files or {}, expSpec.compdb_files or {}),
                }
                if expSpec.includes == nil and #out.includes == 0 and fs.isdir(util.join(ctx.prefix, "include")) then
                    out.includes = { util.join(ctx.prefix, "include") }
                end
                if expSpec.libdirs == nil and #out.libdirs == 0 and fs.isdir(auto_lib_dir(ctx)) then
                    out.libdirs = { auto_lib_dir(ctx) }
                end
                if expSpec.binaries == nil and #out.binaries == 0 and fs.isdir(util.join(ctx.prefix, "bin")) then
                    out.binaries = { util.join(ctx.prefix, "bin") }
                end
                return out
            end
            return {
                name = spec.name,
                version = spec.version,
                _recipe_kind = kind,
                resolve_inputs = function(ctx) return resolve_recipe_inputs(spec, ctx) end,
                build = run_build,
            }
        end

        -- Boundary #78: `recipe.header` with optional probe TU + pure relative Config.cmake & `.pc`.
        local function header_recipe(spec)
            spec = spec or {}
            spec.kind = "header"
            spec.build = spec.build or function(ctx)
                local srcSpec = (ctx.mode_def and ctx.mode_def.source)
                    or (ctx.meta and ctx.meta.modes and ctx.meta.modes.source and ctx.meta.modes.source.source)
                    or spec.source
                if srcSpec and (not ctx.src or not fs.isdir(ctx.src)) then
                    local acq = (ctx.has and ctx.has("plugins/acquire/source-acquire") and ctx.use("plugins/acquire/source-acquire"))
                    or get_acquire()
                    or ctx.use("plugins/acquire/source-acquire")
                    ctx.src = acq.prepare(srcSpec, ctx.src_dir or ctx.build_dir, source_opts_for(ctx))
                elseif not ctx.src then
                    ctx.src = ctx.src_dir
                end
                local h = spec.header or {}
                local incdir = util.join(ctx.prefix, "include")
                local libdir = util.join(ctx.prefix, "lib")
                fs.mkdirs(incdir)
                fs.mkdirs(libdir)
                local hdrs = (h.headers and #h.headers > 0) and h.headers or spec.headers
                if hdrs and #hdrs > 0 then
                    for _, entry in ipairs(hdrs) do
                        local src = util.join(ctx.src, entry.src)
                        local relDst = entry.dst and tostring(entry.dst):gsub("^include/", "") or util.basename(src)
                        copy_tree(src, util.join(incdir, relDst))
                    end
                elseif ctx.src and fs.isdir(util.join(ctx.src, "include")) then
                    for _, name in ipairs(fs.listdir(util.join(ctx.src, "include")) or {}) do
                        copy_tree(util.join(ctx.src, "include", name), util.join(incdir, name))
                    end
                end
                local portName = ctx.name or spec.name or "header"
                local ver = tostring(ctx.version or spec.version or "0.1.0")
                local slug = portName:gsub("%-%-[^/]+", ""):gsub("/", "-")
                local expSpec = type(spec.exports) == "function" and spec.exports(ctx) or (spec.exports or {})
                local hdrDefines = util.uniq(expand(ctx, expSpec.defines))

                -- Compile header probe TU into `compile_commands.json` when `h.include` is set & `cc` is in scope
                if h.include and not (ctx.options and ctx.options.skip_post_install) then
                    local okCc, ccRule = pcall(ctx.use, "plugins/systems/cc")
                    if okCc and ccRule then
                        local cxx = (h.cxx ~= false)
                        local probe = util.join(ctx.build_dir, cxx and "gcpkg_header_probe.cpp" or "gcpkg_header_probe.c")
                        local lines = {}
                        for _, pr in ipairs(h.prelude or {}) do lines[#lines + 1] = "#include <" .. tostring(pr) .. ">" end
                        lines[#lines + 1] = "#include <" .. tostring(h.include) .. ">"
                        lines[#lines + 1] = "int main(void) { return 0; }"
                        fs.mkdirs(ctx.build_dir)
                        fs.write(probe, table.concat(lines, "\n") .. "\n")
                        local activeTc = tc or (ctx.has and ctx.has("plugins/toolchain/c-toolchain") and ctx.use("plugins/toolchain/c-toolchain"))
                        local tcEnv = activeTc and activeTc.build_env(ctx) or {}
                        local depIncs = { incdir }
                        for _, m in ipairs(ctx.deps and ctx.deps() or {}) do
                            for _, d in ipairs(m.includes or {}) do depIncs[#depIncs + 1] = d end
                        end
                        ccRule.compile({
                            sources = { probe },
                            includes = util.uniq(depIncs),
                            defines = hdrDefines,
                            flags = h.flags or (cxx and { "-std=c++17" } or { "-std=c11" }),
                            cxx = cxx,
                            cwd = ctx.build_dir,
                            outdir = util.join(ctx.build_dir, "obj"),
                            exec = ctx.exec,
                            env = util.merge(tcEnv, ctx.env or {}),
                            log = ctx.log,
                            tag = portName,
                        })
                    end
                end

                local cleanVer = ver:match("(%d+%.%d+%.?%d*)") or "0.1.0"
                local cmPkg = h.cmake_package or slug
                local cmTgt = h.cmake_target or (cmPkg .. "::" .. cmPkg)
                atomic.write_cmake_config({
                    prefix = ctx.prefix,
                    package = cmPkg,
                    target = cmTgt,
                    version = cleanVer,
                    kind = "INTERFACE",
                    compile_definitions = hdrDefines,
                })
                atomic.write_pc({
                    prefix = ctx.prefix,
                    name = h.pc_name or slug,
                    description = (ctx.meta and ctx.meta.description) or portName,
                    version = cleanVer,
                    libs = {},
                    no_self_libdir = true,
                })
                return {
                    includes = { incdir },
                    libdirs = { libdir },
                    libs = expand(ctx, expSpec.libs),
                    defines = hdrDefines,
                    binaries = {},
                }
            end
            return define(spec)
        end

        local function meta_recipe(spec)
            spec = spec or {}
            spec.kind = "meta"
            spec.build = spec.build or function(ctx)
                local members, incs, libdirs, libs, bins = {}, {}, {}, {}, {}
                for _, m in ipairs(ctx.deps and ctx.deps() or {}) do
                    if m.name then members[#members + 1] = tostring(m.name) .. "@" .. tostring(m.version or "0") end
                    for _, p in ipairs(m.includes or {}) do incs[#incs + 1] = p end
                    for _, p in ipairs(m.libdirs or {}) do libdirs[#libdirs + 1] = p end
                    for _, l in ipairs(m.libs or {}) do libs[#libs + 1] = l end
                    for _, b in ipairs(m.binaries or {}) do bins[#bins + 1] = b end
                end
                local metaDir = util.join(ctx.prefix, "share", "gcpkg")
                fs.mkdirs(metaDir)
                local uniqMembers = util.uniq(members)
                table.sort(uniqMembers)
                fs.write(util.join(metaDir, tostring(ctx.name or spec.name or "bundle"):gsub("/", "__") .. ".components"),
                    table.concat(uniqMembers, "\n") .. "\n")
                return {
                    meta = true,
                    includes = util.uniq(incs),
                    libdirs = util.uniq(libdirs),
                    libs = util.uniq(libs),
                    binaries = util.uniq(bins),
                }
            end
            return define(spec)
        end

        local function formal_install_recipe(spec, ctx)
            spec = spec or {}
            local mode = ctx.mode or "source"
            local modeDef = ctx.mode_def or {}
            local vfs = ctx.fs
            local rt = ctx.runtime or {}
            if mode == "external" then
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_EXTERNAL_TOOL_MISSING: simulated external tool missing for " .. tostring(ctx.name))
                end
                ctx.record_effect("formal.external_bind", { port = ctx.name, profile = ctx.profile_id })
                return { binaries = {}, includes = {}, libdirs = {}, libs = {} }
            elseif modeDef.channel and modeDef.channel.provider then
                local pkgName = modeDef.channel.package or modeDef.channel.apt or ctx.name
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: simulated host package '" .. tostring(pkgName) .. "' drifted/missing")
                end
                if ctx.pkg_db then
                    ctx.pkg_db:install(pkgName, ctx.version, {
                        allow_host_install = not (ctx.target_facts and ctx.target_facts.allow_host_install == false),
                        faults = ctx.faults,
                    })
                end
                ctx.record_effect("formal.channel_bind", { provider = modeDef.channel.provider, package = pkgName })
                return { binaries = {}, includes = {}, libdirs = {}, libs = {} }
            end
            if modeDef.source and ctx.sim then
                ctx.sim:fetch_source(modeDef.source.url or ("virtual://" .. tostring(ctx.name)), modeDef.source.sha256, {
                    cached = (modeDef.source.sha256 ~= nil and modeDef.source.sha256 ~= "" and not (ctx.faults and ctx.faults.network_down)),
                })
            end
            local incDir = util.join(ctx.prefix, "include")
            local libDir = util.join(ctx.prefix, "lib")
            vfs.mkdirs(incDir); vfs.mkdirs(libDir)
            local libList = spec.libs or {}
            for _, ln in ipairs(libList) do
                local ext = (rt.os == "windows") and ".lib" or ((ctx.features and ctx.features.static) and ".a" or ((rt.os == "macos") and ".dylib" or ".so"))
                vfs.write(util.join(libDir, "lib" .. tostring(ln) .. ext), "VIRTUAL_ARTIFACT:" .. tostring(ctx.name) .. "@" .. tostring(ctx.version))
            end
            local abiReq = {
                os = rt.os,
                arch = rt.arch,
                libc = rt.libc,
                min_glibc = (rt.libc == "glibc") and rt.max_glibc or nil,
                stdlib = spec.cxx and rt.stdlib or nil,
                min_glibcxx = (spec.cxx and rt.stdlib == "libstdc++") and rt.max_glibcxx or nil,
                min_cxxabi = (spec.cxx and rt.stdlib == "libstdc++") and rt.max_cxxabi or nil,
                cxx11_abi = (spec.cxx and rt.stdlib == "libstdc++") and rt.cxx11_abi or nil,
                crt_linkage = (spec.cxx and rt.stdlib == "msvc-stl") and rt.crt_linkage or nil,
            }
            return {
                includes = { util.join(ctx.final_prefix or ctx.prefix, "include") },
                libdirs = { util.join(ctx.final_prefix or ctx.prefix, "lib") },
                libs = libList,
                binaries = {},
                abi_requirements = abiReq,
            }
        end

        local api = {
            define = define,
            header = header_recipe,
            meta = meta_recipe,
            auto = function(spec) spec = spec or {}; spec.kind = "auto"; return define(spec) end,
            atomic = atomic,
            options = optionsMod,
            helpers = helpersMod,
            acquire = acquire,
            relocate_text = textReloc,
            resolve_inputs = function(ctx) return resolve_recipe_inputs({}, ctx) end,
            acquire_source = function(ctx, spec)
                local wrapped = (type(spec) == "table") and (spec.source and spec or { source = spec }) or {}
                return prepare_source(wrapped, ctx)
            end,
            install_channel = function(ctx) return run_non_source_mode({}, ctx) end,
            formal_install = function(ctx, spec) return formal_install_recipe(spec, ctx) end,
            detect_build_system = detect_build_system,
        }
        setmetatable(api, {
            __index = function(_, kind)
                if type(kind) ~= "string" or kind:sub(1, 1) == "_" then return nil end
                return function(spec)
                    spec = spec or {}
                    spec.kind = kind
                    return define(spec)
                end
            end,
        })

        return {
            api = api,
            services = {
                recipe = { default = { name = "recipe", impl = api, priority = 10 } },
            },
            modules = {
                ["gcpkg.recipe"] = api,
                ["gcpkg.atomic"] = atomic,
            },
        }
    end,
}
