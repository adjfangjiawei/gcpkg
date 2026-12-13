-- GNU Make Build-System Plugin (Boundaries #12, #32).
-- Resolves `make` strictly from `ports/gmake--gnu` in scope (ZERO bare host fallback).
local util = require("gcpkg.util")

local function make_value(s)
    return (tostring(s or ""):gsub("\\", "\\\\"):gsub("#", "\\#"):gsub("%$", "$$"))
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
        local isWin = (util.path_sep() == ";")

        local function resolve_make(o)
            if o and type(o.program) == "string" and o.program ~= "" then return o.program end
            local dep = scope:dep("ports/gmake--gnu")
            local bin = find_dep_bin(fs, dep, isWin and { "make.exe", "gmake.exe", "make" } or { "make", "gmake" })
            if bin then return bin end
            if o and type(o.ctx_dep) == "function" then
                local cdep = o.ctx_dep("ports/gmake--gnu")
                local cbin = find_dep_bin(fs, cdep, isWin and { "make.exe", "gmake.exe", "make" } or { "make", "gmake" })
                if cbin then return cbin end
            end
            error("E_HOST_TOOL_FORBIDDEN: make binary not found in installed ports/gmake--gnu")
        end

        local function run(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local cmd = { resolve_make(o) }
            if o.jobs then
                cmd[#cmd + 1] = "-j"
                cmd[#cmd + 1] = tostring(o.jobs)
            end
            for _, a in ipairs(o.args or {}) do cmd[#cmd + 1] = tostring(a) end
            for _, k in ipairs(util.keys(o.vars or {})) do
                cmd[#cmd + 1] = k .. "=" .. tostring(o.vars[k])
            end
            for _, t in ipairs(o.targets or {}) do cmd[#cmd + 1] = tostring(t) end
            return exec(cmd, { cwd = o.cwd or o.src, log = o.log, env = o.env })
        end

        local function install_step(o)
            o = o or {}
            local targets = (type(o.targets) == "table" and #o.targets > 0) and o.targets or { "install" }
            return run(util.merge(o, { targets = targets }))
        end

        local function all(o)
            o = o or {}
            local base = util.merge(o, { cwd = o.cwd or o.src })
            run(base)
            if o.install_target ~= "" and o.skip_install ~= true then
                install_step(util.merge(base, { targets = { o.install_target or "install" } }))
            end
            return {}
        end

        local function run_recipe(spec, ctx, h)
            local opt = ctx.options or {}
            local mopts = ctx.manifest_options or {}
            local cfg = spec.make or {}
            local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
            local vars = util.merge(
                mopts.vars or {},
                type(cfg.vars) == "function" and cfg.vars(ctx) or cfg.vars or {},
                mopts.override_vars or {}
            )
            if ctx.env then
                if not vars.CC and ctx.env.CC then vars.CC = ctx.env.CC end
                if not vars.CXX and ctx.env.CXX then vars.CXX = ctx.env.CXX end
            end
            local rawTargets = opt.targets or (type(cfg.targets) == "function" and cfg.targets(ctx) or cfg.targets) or {}
            local targets = util.deepcopy(rawTargets)
            if cfg.pass_args ~= false then
                local allArgs = h.apply_args(h.feature_args or {}, opt)
                for _, a in ipairs(allArgs) do
                    local k, v = tostring(a):match("^([%w_]+)=(.*)$")
                    if k then vars[k] = v else targets[#targets + 1] = a end
                end
            end
            for k, v in pairs(opt.vars or {}) do vars[k] = v end
            local buildEnv = h.with_build_type_env(ctx.env, h.build_type, opt.pic)
            local program = opt.program or cfg.program
            run({
                program = program,
                ctx_dep = ctx.dep,
                cwd = srcDir,
                exec = ctx.exec,
                log = ctx.log,
                jobs = opt.jobs or cfg.jobs or ctx.jobs,
                env = buildEnv,
                vars = vars,
                targets = targets,
            })
            local installTarget = (opt.install_target ~= nil) and opt.install_target or cfg.install_target
            if installTarget and installTarget ~= "" then
                run({
                    program = program,
                    ctx_dep = ctx.dep,
                    cwd = srcDir,
                    exec = ctx.exec,
                    log = ctx.log,
                    jobs = opt.jobs or cfg.jobs or ctx.jobs,
                    env = buildEnv,
                    vars = vars,
                    targets = { installTarget },
                })
            end
            return {}
        end

        local function inject_prepare(ictx)
            local dir, h = ictx.dir, ictx.helpers
            local mkFile = util.join(dir, "gcpkg-flags.mk")
            local wrapper = util.join(dir, isWin and "gcpkg-make.cmd" or "gcpkg-make.sh")
            return {
                files = { make_flags = mkFile, make_wrapper = wrapper },
                env = { GCPKG_MAKE_FLAGS_FILE = mkFile, MAKE_FLAGS_FILE = mkFile },
                env_lines = {
                    "export GCPKG_MAKE_FLAGS_FILE=" .. h.shquote(mkFile),
                    "export MAKE_FLAGS_FILE=" .. h.shquote(mkFile),
                },
            }
        end

        local function inject_write(ictx)
            local f, files, h = ictx.flags, ictx.files, ictx.helpers
            local prof = tc.target_profile(ictx.target_facts)
            local tcFlags = table.concat(tc.compile_flags(prof), " ")
            local cxxAbi = table.concat(tc.cxx_abi_flags(prof), " ")
            local ldExtra = table.concat(util.concat(tc.linker_flags(), tc.abi_link_flags(prof)), " ")

            local lines = {
                "# Generated by gcpkg (plugins/systems/make) -- include with `-include`.",
                "GCPKG_ROOT := " .. make_value(files.root),
                "GCPKG_INJECT_DIR := " .. make_value(files.dir),
                "GCPKG_TARGET_PROFILE := " .. make_value(prof.id),
                "GCPKG_INSTALL_PREFIX := " .. make_value(files.install_prefix),
                "GCPKG_PKG_CONFIG_PATH := " .. make_value(h.colon(f.pkgconfig_dirs)),
                "GCPKG_CPPFLAGS := " .. make_value(f.cppflags),
                "GCPKG_CFLAGS := " .. make_value(util.trim((f.cppflags or "") .. " " .. tcFlags)),
                "GCPKG_CXXFLAGS := " .. make_value(util.trim((f.cppflags or "") .. " " .. tcFlags .. " " .. cxxAbi)),
                "GCPKG_LDFLAGS := " .. make_value(util.trim((f.ldflags or "") .. " " .. tcFlags .. " " .. ldExtra)),
                "GCPKG_LDLIBS := " .. make_value(f.ldlibs),
            }
            for _, k in ipairs(util.keys(ictx.make_vars or {})) do
                lines[#lines + 1] = k .. " := " .. make_value(ictx.make_vars[k])
            end
            fs.write(files.make_flags, table.concat(lines, "\n") .. "\n")

            local okBin, makeBin = pcall(resolve_make)
            local cmdBin = (okBin and makeBin) or "make"
            local body = isWin
                and ("call \"" .. files.env .. "\"\r\n\"" .. cmdBin .. "\" \"PREFIX=" .. tostring(files.install_prefix):gsub('"', '\\"') .. "\" %*")
                or (". " .. h.shquote(files.env) .. "\nexec " .. h.shquote(cmdBin) ..
                    " \"CC=${CC}\" \"CXX=${CXX}\" \"CPPFLAGS=${CPPFLAGS}\" \"CFLAGS=${CFLAGS}\" " ..
                    "\"CXXFLAGS=${CXXFLAGS}\" \"LDFLAGS=${LDFLAGS}\" \"LDLIBS=${LDLIBS}\" " ..
                    "\"PREFIX=" .. tostring(files.install_prefix):gsub('"', '\\"') .. "\" \"$@\"\n")
            h.write_wrapper(files.make_wrapper, body)
            return { executables = { files.make_wrapper } }
        end

        local function has_install_target(src)
            for _, name in ipairs({ "Makefile", "makefile", "GNUmakefile" }) do
                local p = util.join(src, name)
                if fs.isfile(p) then
                    local text = fs.read(p) or ""
                    if text:match("[\r\n]%s*install%s*:") or text:match("^%s*install%s*:") then
                        return true
                    end
                end
            end
            return false
        end

        local function run_inner(ctx, opts, compdb, h)
            local files = (ctx and ctx.inject and ctx.inject.files) or {}
            local env = ctx.env or {}
            local vars = {
                CC = env.CC or tc.compiler("cc"),
                CXX = env.CXX or tc.compiler("cxx"),
                CPPFLAGS = env.CPPFLAGS or "",
                CFLAGS = env.CFLAGS or "",
                CXXFLAGS = env.CXXFLAGS or "",
                LDFLAGS = env.LDFLAGS or "",
                LDLIBS = env.LDLIBS or "",
                PREFIX = files.install_prefix,
            }
            local common = {
                cwd = ctx.project_dir,
                exec = ctx.exec,
                ctx_dep = ctx.dep,
                log = ctx.log,
                jobs = ctx.jobs,
                env = ctx.env,
                vars = vars,
            }
            run(common)
            if has_install_target(ctx.project_dir) then
                run(util.merge(common, { targets = { "install" } }))
            end
            if h and h.collect_compdb then h.collect_compdb(ctx, opts, compdb) end
        end

        local api = {
            name = "make",
            priority = 210,
            markers = { "Makefile", "makefile", "GNUmakefile" },
            resolve_make = resolve_make,
            run = run,
            install = install_step,
            all = all,
            run_recipe = run_recipe,
            run_inner = run_inner,
            inject_prepare = inject_prepare,
            inject_write = inject_write,
            translate_option = function(def, val, isOverridden, res)
                if not def.var then return false end
                local k = tostring(def.var)
                local v = (type(val) == "boolean") and tostring(val and (def.on_value or "1") or (def.off_value or "0")) or tostring(val)
                res.vars = res.vars or {}
                res.override_vars = res.override_vars or {}
                res.vars[k] = v
                if isOverridden then res.override_vars[k] = v end
                return true
            end,
            describe_option = function(def)
                return def.var and (tostring(def.var) .. "=...") or nil
            end,
        }
        return {
            api = api,
            services = {
                build_systems = {
                    make = { name = "make", impl = api, priority = 210 },
                },
            },
        }
    end,
}
