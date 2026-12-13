-- GN + Ninja Meta-Build System Plugin (Boundary #78: ZERO `CANON_*` legacy variables).
local util = require("gcpkg.util")
local json = require("gcpkg.json")

local function json_list(list)
    if type(list) ~= "table" or #list == 0 then return "[]" end
    return json.encode(list)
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

        local function resolve_gn(o)
            if o and type(o.gn) == "string" and o.gn ~= "" then return o.gn end
            local dep = scope:dep("ports/gn--timniederhausen")
            local bin = find_dep_bin(fs, dep, isWin and { "gn.exe", "gn" } or { "gn" })
            if bin then return bin end
            if o and type(o.ctx_dep) == "function" then
                local cbin = find_dep_bin(fs, o.ctx_dep("ports/gn--timniederhausen"), isWin and { "gn.exe", "gn" } or { "gn" })
                if cbin then return cbin end
            end
            error("E_HOST_TOOL_FORBIDDEN: gn binary not found in installed ports/gn--timniederhausen")
        end

        local function resolve_ninja(o)
            if o and type(o.ninja) == "string" and o.ninja ~= "" then return o.ninja end
            local dep = scope:dep("ports/ninja--ninja-build")
            local bin = find_dep_bin(fs, dep, isWin and { "ninja.exe", "ninja" } or { "ninja" })
            if bin then return bin end
            if o and type(o.ctx_dep) == "function" then
                local cbin = find_dep_bin(fs, o.ctx_dep("ports/ninja--ninja-build"), isWin and { "ninja.exe", "ninja" } or { "ninja" })
                if cbin then return cbin end
            end
            error("E_HOST_TOOL_FORBIDDEN: ninja binary not found in installed ports/ninja--ninja-build")
        end

        local function gen(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local src = assert(o.src, "gn.gen: missing src")
            local out = o.build_dir or util.join(src, "out")
            fs.mkdirs(out)
            local cmd = { resolve_gn(o), "gen", out, "--export-compile-commands" }
            local args = o.args or {}
            if type(args) == "string" and args ~= "" then
                cmd[#cmd + 1] = "--args=" .. args
            elseif type(args) == "table" and #args > 0 then
                cmd[#cmd + 1] = "--args=" .. table.concat(args, " ")
            end
            for _, a in ipairs(o.extra_args or {}) do cmd[#cmd + 1] = tostring(a) end
            exec(cmd, { cwd = src, log = o.log, env = o.env })
            return out
        end

        local function build_step(o)
            o = o or {}
            local exec = o.exec or function(cmd, opts) return scope:exec(cmd, opts) end
            local out = o.build_dir or util.join(assert(o.src, "gn.build: missing src/build_dir"), "out")
            local cmd = { resolve_ninja(o), "-C", out }
            if o.jobs then
                cmd[#cmd + 1] = "-j"
                cmd[#cmd + 1] = tostring(o.jobs)
            end
            for _, t in ipairs(o.targets or {}) do cmd[#cmd + 1] = tostring(t) end
            exec(cmd, { cwd = o.src or out, log = o.log, env = o.env })
            return out
        end

        local function all(o)
            local out = gen(o)
            build_step(util.merge(o, { build_dir = out }))
            local cdb = util.join(out, "compile_commands.json")
            return { compdb_files = fs.isfile(cdb) and { cdb } or {} }
        end

        local function run_recipe(spec, ctx, h)
            local opt = ctx.options or {}
            local mopts = ctx.manifest_options or {}
            local cfg = spec.gn or {}
            local srcDir = opt.source_subdir and util.join(ctx.src, opt.source_subdir)
                or (cfg.source and util.join(ctx.src, cfg.source) or ctx.src)
            local a = type(cfg.args) == "function" and cfg.args(ctx) or cfg.args
            if type(a) == "string" then a = { a } end
            local rawArgs = util.concat(mopts.gn_args or {}, util.deepcopy(a or {}), h.feature_args or {}, mopts.override_gn_args or {})
            local args = h.apply_args(rawArgs, opt)
            return all({
                src = srcDir,
                build_dir = ctx.build_dir,
                prefix = ctx.prefix,
                exec = ctx.exec,
                ctx_dep = ctx.dep,
                log = ctx.log,
                jobs = opt.jobs or cfg.jobs or ctx.jobs,
                env = ctx.env,
                args = args,
                targets = opt.targets or cfg.targets or {},
                gn = cfg.gn,
                ninja = cfg.ninja,
            })
        end

        local function inject_prepare(ictx)
            local dir, h = ictx.dir, ictx.helpers
            local gni = util.join(dir, "gcpkg-gn.gni")
            local args = util.join(dir, "gcpkg-gn-args.gn")
            local wrapper = util.join(dir, isWin and "gcpkg-gn.cmd" or "gcpkg-gn.sh")
            return {
                files = { gn_gni = gni, gn_args = args, gn_wrapper = wrapper },
                env = { GCPKG_GN_GNI = gni, GCPKG_GN_ARGS_FILE = args, GN_GNI_FILE = gni },
                env_lines = {
                    "export GCPKG_GN_GNI=" .. h.shquote(gni),
                    "export GCPKG_GN_ARGS_FILE=" .. h.shquote(args),
                    "export GN_GNI_FILE=" .. h.shquote(gni),
                },
                make_vars = { GCPKG_GN_GNI = gni },
            }
        end

        local function inject_write(ictx)
            local f, files, h = ictx.flags, ictx.files, ictx.helpers
            local prof = tc.target_profile(ictx.target_facts)
            local tcFlags = tc.compile_flags(prof)
            local cFlags = util.uniq(util.concat(f.cflags or {}, tcFlags))
            local cxxFlags = util.uniq(util.concat(f.cflags or {}, tcFlags, tc.cxx_abi_flags(prof)))
            local ldFlags = util.uniq(util.concat(f.link_args or {}, tcFlags, tc.abi_link_flags(prof), tc.linker_flags()))
            local function line(name, value) return name .. " = " .. value end
            local assignments = {
                line("gcpkg_root", json.encode(files.root)),
                line("gcpkg_inject_dir", json.encode(files.dir)),
                line("gcpkg_target_profile", json.encode(prof.id)),
                line("gcpkg_install_prefix", json.encode(files.install_prefix)),
                line("gcpkg_deps_json", json.encode(files.deps)),
                line("gcpkg_prefixes", json_list(f.prefixes)),
                line("gcpkg_include_dirs", json_list(f.includes)),
                line("gcpkg_lib_dirs", json_list(f.libdirs)),
                line("gcpkg_bin_dirs", json_list(f.binaries)),
                line("gcpkg_defines", json_list(f.defines)),
                line("gcpkg_libs", json_list(f.libs)),
                line("gcpkg_cflags", json_list(cFlags)),
                line("gcpkg_cflags_c", json_list(cFlags)),
                line("gcpkg_cflags_cc", json_list(cxxFlags)),
                line("gcpkg_ldflags", json_list(ldFlags)),
                line("gcpkg_pkg_config_path", json.encode(h.colon(f.pkgconfig_dirs))),
            }
            if files.conan then
                assignments[#assignments + 1] = line("gcpkg_conan_json", json.encode(files.conan))
            end
            local gniOut = util.concat({
                "# Generated by gcpkg (plugins/systems/gn) -- optional GN import.",
            }, assignments)
            fs.write(files.gn_gni, table.concat(gniOut, "\n") .. "\n")
            fs.write(files.gn_args, table.concat(assignments, "\n") .. "\n")
            local okBin, gnBin = pcall(resolve_gn)
            local cmdBin = (okBin and gnBin) or "gn"
            local body = isWin
                and ("call \"" .. files.env .. "\"\r\n\"" .. cmdBin .. "\" gen --export-compile-commands --root=\"" .. files.project_dir .. "\" %*")
                or (". " .. h.shquote(files.env) .. "\nexec " .. h.shquote(cmdBin) ..
                    " gen --export-compile-commands --root=" .. h.shquote(files.project_dir) .. " \"$@\"\n")
            h.write_wrapper(files.gn_wrapper, body)
            return { executables = { files.gn_wrapper } }
        end

        local function run_inner(ctx, opts, compdb, h)
            local files = (ctx and ctx.inject and ctx.inject.files) or {}
            local args
            local buildGnPath = util.join(ctx.project_dir, "BUILD.gn")
            local buildGn = fs.isfile(buildGnPath) and (fs.read(buildGnPath) or "") or ""
            if buildGn:find("gcpkg_", 1, true) and files.gn_args and fs.isfile(files.gn_args) then
                args = fs.read(files.gn_args) or ""
            end
            local res = all({
                src = ctx.project_dir,
                build_dir = opts.build_dir or ctx.build_dir or files.build_dir,
                exec = ctx.exec,
                ctx_dep = ctx.dep,
                log = ctx.log,
                jobs = ctx.jobs,
                env = ctx.env,
                args = args,
                extra_args = { "--root=" .. ctx.project_dir },
            })
            for _, p in ipairs(res.compdb_files or {}) do compdb[#compdb + 1] = p end
            if h and h.collect_compdb then h.collect_compdb(ctx, opts, compdb) end
        end

        local api = {
            name = "gn",
            priority = 20,
            markers = { ".gn", "BUILD.gn" },
            resolve_gn = resolve_gn,
            resolve_ninja = resolve_ninja,
            gen = gen,
            build = build_step,
            all = all,
            run_recipe = run_recipe,
            run_inner = run_inner,
            inject_prepare = inject_prepare,
            inject_write = inject_write,
            translate_option = function(def, val, isOverridden, res)
                if not def.gn then return false end
                local expr
                if type(val) == "boolean" then expr = tostring(def.gn) .. "=" .. (val and "true" or "false")
                elseif type(val) == "number" then expr = tostring(def.gn) .. "=" .. tostring(val)
                else expr = tostring(def.gn) .. '="' .. tostring(val) .. '"' end
                res.gn_args = res.gn_args or {}
                res.override_gn_args = res.override_gn_args or {}
                res.gn_args[#res.gn_args + 1] = expr
                if isOverridden then res.override_gn_args[#res.override_gn_args + 1] = expr end
                return true
            end,
            describe_option = function(def)
                return def.gn and ("gn:" .. tostring(def.gn)) or nil
            end,
        }
        return {
            api = api,
            services = {
                build_systems = {
                    gn = { name = "gn", impl = api, priority = 20 },
                },
            },
        }
    end,
}
