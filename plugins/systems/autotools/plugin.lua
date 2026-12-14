-- GNU Autotools Build-System Plugin (Boundaries #12, #32).
-- Architectural guarantees:
--   - Resolves `sh` strictly from `ports/posix-tools` and `autoreconf` from `ports/autoconf--gnu`
--     when `[gnu]` is enabled (ZERO bare `"bash"` or host `/usr/bin` leakage!).
--   - Delegates `make` execution strictly to `scope:use("plugins/systems/make")`.
--   - Deduplicates `--enable-`/`--disable-`/`--with-`/`--without-` flags cleanly.
local util = require("gcpkg.util")

local LINKAGE_FLAGS = {
    shared = { "--enable-shared", "--disable-static" },
    static = { "--disable-shared", "--enable-static" },
    both = { "--enable-shared", "--enable-static" },
}

local function dedup_args(args)
    local lastIdx = {}
    local function keyOf(a)
        local s = tostring(a)
        local k = s:match("^%-%-enable%-([^=]+)") or s:match("^%-%-disable%-([^=]+)")
        if k then return "enable:" .. k end
        k = s:match("^%-%-with%-([^=]+)") or s:match("^%-%-without%-([^=]+)")
        if k then return "with:" .. k end
        k = s:match("^%-D([^:=]+)")
        if k then return "define:" .. k end
        return nil
    end
    for i, a in ipairs(args or {}) do
        local k = keyOf(a)
        if k then lastIdx[k] = i end
    end
    local out = {}
    for i, a in ipairs(args or {}) do
        local k = keyOf(a)
        if not k or lastIdx[k] == i then out[#out + 1] = a end
    end
    return out
end

local function find_dep_bin(fs, dep, names)
    if not dep then return nil end
    if type(dep.bin_map) == "table" then
        for _, n in ipairs(names) do
            if dep.bin_map[n] and fs.isfile(dep.bin_map[n]) then return dep.bin_map[n] end
        end
    end
    if dep.prefix then
        for _, n in ipairs(names) do
            local cand = util.join(dep.prefix, "bin", n)
            if fs.isfile(cand) then return cand end
        end
    end
    return nil
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local tc = scope:use("plugins/toolchain/c-toolchain")
        local makeApi = scope:use("plugins/systems/make")

        local function resolve_sh()
            local dep = scope:dep("ports/posix-tools")
            local bin = find_dep_bin(fs, dep, { "sh", "bash" })
            if bin then return bin end
            error("E_HOST_TOOL_FORBIDDEN: POSIX sh not found in installed ports/posix-tools")
        end

        local function resolve_autoreconf()
            local dep = scope:dep("ports/autoconf--gnu")
            local bin = find_dep_bin(fs, dep, { "autoreconf" })
            if bin then return bin end
            error("E_PLUGIN_NOT_INSTALLED: autoreconf requires plugins/systems/autotools[gnu] (ports/autoconf--gnu)")
        end

        local function ensure_configure(o)
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local configurePath = o.configure or util.join(o.src, "configure")
            if fs.isfile(configurePath) then return configurePath end
            local shBin = resolve_sh()
            local autogen = util.join(o.src, "autogen.sh")
            if fs.isfile(autogen) then
                exec({ shBin, autogen }, { cwd = o.src, log = o.log, env = util.merge(o.env or {}, { NOCONFIGURE = "1" }) })
            elseif fs.isfile(util.join(o.src, "configure.ac")) or fs.isfile(util.join(o.src, "configure.in")) then
                local autoreconf = resolve_autoreconf()
                exec({ autoreconf, "-fi" }, { cwd = o.src, log = o.log, env = o.env })
            end
            return configurePath
        end

        local function toolchain_args(prof, hostFacts)
            if not tc.is_cross(prof, hostFacts) then return {} end
            local out = { "--host=" .. tostring(prof.gnu_triple or prof.llvm_triple) }
            local okHost, hostProf = pcall(tc.target_profile, hostFacts)
            if okHost and hostProf and (hostProf.gnu_triple or hostProf.llvm_triple) then
                out[#out + 1] = "--build=" .. tostring(hostProf.gnu_triple or hostProf.llvm_triple)
            end
            return out
        end

        local function configure(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local src = assert(o.src, "autotools.configure: missing src")
            local cwd = o.cwd or src
            fs.mkdirs(cwd)
            local configurePath = ensure_configure(o)
            local shBin = resolve_sh()
            local prof = o.profile or tc.target_profile(o)

            local useDestdir = (util.path_sep() == ":" and type(o.final_prefix) == "string"
                                and o.final_prefix:sub(1, 1) == "/" and o.final_prefix ~= o.prefix
                                and o.use_destdir ~= false)
            local cfgPrefix = useDestdir and o.final_prefix or tostring(o.prefix or util.join(cwd, "install"))
            local raw = { "--prefix=" .. cfgPrefix }
            for _, a in ipairs(o.args or {}) do raw[#raw + 1] = tostring(a) end
            for _, a in ipairs(toolchain_args(prof, o.host_facts)) do raw[#raw + 1] = a end

            local cmd = { shBin, configurePath }
            for _, a in ipairs(dedup_args(raw)) do cmd[#cmd + 1] = a end
            exec(cmd, { cwd = cwd, log = o.log, env = o.env })
        end

        -- WSL/NTFS mounts can give pre-generated release-tarball files older mtimes than
        -- configure.ac/Makefile.am. Touch only generated files using `ports/posix-tools` sh/find/touch.
        local function fix_timestamps(o)
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local src = o.src
            if not (fs.isfile(util.join(src, "aclocal.m4")) or fs.isfile(util.join(src, "Makefile.in"))) then
                return
            end
            local shBin = resolve_sh()
            local script = util.join(src, ".gcpkg-autotools-timestamps.sh")
            fs.write(script, [=[
set -e
cd "$1" || exit 1
find . -type f \( -name 'aclocal.m4' -o -name 'configure' \
     -o -name 'config.h.in' -o -name 'config-h.in' -o -name 'config.h.in~' -o -name 'Makefile.in' \
     -o -name 'config.guess' -o -name 'config.sub' -o -name 'ltmain.sh' \
     -o -name 'missing' -o -name 'compile' -o -name 'depcomp' \
     -o -name 'install-sh' -o -name 'test-driver' -o -name 'mkinstalldirs' \
     \) -exec touch {} +
for f in aclocal.m4 configure config.h.in; do
    if [ -f "$f" ]; then touch "$f"; fi
done
find . -name 'Makefile.in' -exec touch {} +
find . -type f \( -name '*.1' -o -name '*.3' -o -name '*.info' -o -name '*.info-*' \) -exec touch {} +
]=])
            exec({ shBin, script, src }, { cwd = src, log = o.log, env = o.env })
        end

        local function move_tree_contents(srcDir, dstDir)
            if not fs.isdir(srcDir) then return end
            fs.mkdirs(dstDir)
            for _, name in ipairs(fs.listdir(srcDir) or {}) do
                local s = util.join(srcDir, name)
                local d = util.join(dstDir, name)
                if not fs.rename(s, d) then
                    if fs.is_symlink(s) then
                        local tgt = fs.readlink(s)
                        if tgt then fs.symlink(tgt, d) end
                        fs.rm(s)
                    elseif fs.isdir(s) then
                        move_tree_contents(s, d)
                        fs.rm(s)
                    else
                        fs.copy(s, d)
                        fs.rm(s)
                    end
                end
            end
        end

        local function all(o)
            o = o or {}
            local useDestdir = (util.path_sep() == ":" and type(o.final_prefix) == "string"
                                and o.final_prefix:sub(1, 1) == "/" and o.final_prefix ~= o.prefix
                                and o.use_destdir ~= false)
            configure(o)
            if o.fix_timestamps ~= false then fix_timestamps(o) end
            local base = util.merge(o, { cwd = o.cwd or o.src })
            makeApi.run(util.merge(base, { targets = o.targets or {} }))
            if o.skip_install ~= true and o.install_target ~= "" then
                if useDestdir then
                    local destRoot = util.join(o.build_dir or o.cwd or o.src, ".gcpkg-destdir")
                    if fs.isdir(destRoot) then fs.rm(destRoot) end
                    fs.mkdirs(destRoot)
                    local instVars = util.merge(o.vars or {}, { DESTDIR = destRoot })
                    makeApi.run(util.merge(base, {
                        vars = instVars,
                        targets = { o.install_target or "install" },
                    }))
                    local stagedRoot = destRoot .. o.final_prefix
                    move_tree_contents(stagedRoot, o.prefix)
                    pcall(fs.rm, destRoot)
                else
                    makeApi.run(util.merge(base, { targets = { o.install_target or "install" } }))
                end
            end
            return {}
        end

        local function run_recipe(spec, ctx, h)
            local opt = ctx.options or {}
            local mopts = ctx.manifest_options or {}
            local cfg = spec.autotools or {}
            local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
            local cfgArgs = type(cfg.args) == "function" and cfg.args(ctx) or cfg.args or {}
            local rawArgs = util.concat(mopts.args or {}, util.deepcopy(cfgArgs), h.feature_args or {}, mopts.override_args or {})
            for _, flag in ipairs(LINKAGE_FLAGS[h.linkage] or {}) do rawArgs[#rawArgs + 1] = flag end
            if opt.pic == true then rawArgs[#rawArgs + 1] = "--with-pic"
            elseif opt.pic == false then rawArgs[#rawArgs + 1] = "--without-pic" end
            local args = h.apply_args(rawArgs, opt)
            local vars = util.merge(
                mopts.vars or {},
                type(cfg.vars) == "function" and cfg.vars(ctx) or cfg.vars or {},
                mopts.override_vars or {},
                opt.vars or {}
            )
            local cfgEnv = type(cfg.env) == "function" and cfg.env(ctx) or cfg.env or {}
            local mergedEnv = util.merge(
                h.with_build_type_env(ctx.env, h.build_type, nil) or {},
                cfgEnv,
                opt.env or {}
            )
            local buildCwd = (cfg.in_source == true) and srcDir or (ctx.build_dir or srcDir)
            return all({
                src = srcDir,
                cwd = buildCwd,
                build_dir = ctx.build_dir,
                configure = cfg.configure and util.join(srcDir, cfg.configure) or nil,
                prefix = ctx.prefix,
                final_prefix = ctx.final_prefix or ctx.logical_prefix,
                use_destdir = cfg.use_destdir,
                exec = ctx.exec,
                ctx_dep = ctx.dep,
                host_facts = ctx.host_facts,
                profile = ctx.target_facts and tc.target_profile(ctx.target_facts) or nil,
                log = ctx.log,
                jobs = opt.jobs or cfg.jobs or ctx.jobs,
                env = mergedEnv,
                args = args,
                vars = vars,
                targets = opt.targets or cfg.targets,
                install_target = opt.install_target or cfg.install_target or "install",
                skip_install = cfg.skip_install,
            })
        end

        local function detect_version(srcDir)
            local p = util.join(srcDir, "configure.ac")
            if fs.isfile(p) then
                local ac = fs.read(p) or ""
                return ac:match("AC_INIT%s*%([^,]+,%s*%[?([%d%.]+)%]?")
            end
            return nil
        end

        local api = {
            name = "autotools",
            priority = 200,
            markers = { "configure", "configure.ac", "configure.in", "autogen.sh" },
            dedup_args = dedup_args,
            configure = configure,
            fix_timestamps = fix_timestamps,
            all = all,
            run_recipe = run_recipe,
            toolchain_args = toolchain_args,
            detect_version = detect_version,
            relocatable_patterns = function()
                return { subdirs = {}, extensions = { "%.la$" } }
            end,
            inject_prepare = function(ictx)
                local f, h = ictx.flags, ictx.helpers
                local dirs = {}
                for _, p in ipairs(f.prefixes or {}) do dirs[#dirs + 1] = util.join(p, "share", "aclocal") end
                local aclPath = h.colon(dirs)
                local envLines = {}
                if aclPath ~= "" then
                    envLines[#envLines + 1] = "export ACLOCAL_PATH=" .. h.shquote(aclPath) .. "${ACLOCAL_PATH:+:$ACLOCAL_PATH}"
                end
                return {
                    env = { ACLOCAL_PATH = aclPath },
                    env_lines = envLines,
                }
            end,
            translate_option = function(def, val, isOverridden, res)
                local handled = false
                res.args = res.args or {}
                res.override_args = res.override_args or {}
                if def.enable then
                    handled = true
                    local flag = (def.type == "bool")
                        and ((val and "--enable-" or "--disable-") .. def.enable)
                        or ("--enable-" .. def.enable .. "=" .. tostring(val))
                    res.args[#res.args + 1] = flag
                    if isOverridden then res.override_args[#res.override_args + 1] = flag end
                end
                if def.with then
                    handled = true
                    local flag = (def.type == "bool")
                        and ((val and "--with-" or "--without-") .. def.with)
                        or ("--with-" .. def.with .. "=" .. tostring(val))
                    res.args[#res.args + 1] = flag
                    if isOverridden then res.override_args[#res.override_args + 1] = flag end
                end
                return handled
            end,
            describe_option = function(def)
                if def.enable then return "--enable-" .. tostring(def.enable) end
                if def.with then return "--with-" .. tostring(def.with) end
                return nil
            end,
        }
        return {
            api = api,
            services = {
                build_systems = {
                    autotools = { name = "autotools", impl = api, priority = 200 },
                },
            },
        }
    end,
}
