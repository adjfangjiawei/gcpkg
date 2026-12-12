-- Install channel plugin: conan
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

local M = { name = "conan", kind = "foreign" }

function M.probe()
    if gcpkg.have("conan") then
        local out, code = gcpkg.capture({ "conan", "--version" })
        if code == 0 then return true, (out or ""):gsub("%s+$", "") end
    end
    return false, "conan not found"
end

function M.resolve(ref, cfg)
    local ok, detail = M.probe()
    if not ok then error("conan channel unavailable: " .. tostring(detail)) end
    local out, code = gcpkg.capture({ "conan", "cache", "path", ref })
    if code ~= 0 or not out or util.trim(out) == "" then
        error("conan cannot locate cached package '" .. tostring(ref) .. "' (run `conan install --requires=" .. tostring(ref) .. "` first)")
    end
    local pfx = util.trim(out:match("[^\r\n]+") or "")
    local inc = util.join(pfx, "include")
    local lib = util.join(pfx, "lib")
    return {
        schema = 1,
        external = true,
        name = "conan:" .. ref,
        key = "conan-" .. tostring(ref):gsub("[^%w%._%-]", "_"),
        version = tostring(ref):match("/([^@]+)") or "conan",
        prefix = pfx,
        scope = "system",
        relocation = { strategy = "reinstall", needs_patchelf = false, needs_prefix_rewrite = false, elf_count = 0 },
        includes = fs.isdir(inc) and { inc } or {},
        libdirs = fs.isdir(lib) and { lib } or {},
        libs = {}, defines = {}, link_flags = {}, binaries = {},
        deps = {}, features = {}, provides = {},
    }
end

-- Dependency injection plugin hooks for Conan (with `canon` compatibility alias),
-- invoked generically by `lua/gcpkg/inject.lua`.
local json = require("gcpkg.json")

function M.inject_prepare(ictx)
    local dir, f, files, h = ictx.dir, ictx.flags, ictx.files, ictx.helpers
    local conanJson = util.join(dir, "gcpkg-conan.json")
    local canonJson = util.join(dir, "gcpkg-canon.json")
    local conanEnv = util.join(dir, "gcpkg-conan-env.sh")
    local canonEnv = util.join(dir, "gcpkg-canon-env.sh")
    local conanWrap = util.join(dir, "gcpkg-conan.sh")
    local canonWrap = util.join(dir, "gcpkg-canon.sh")

    local env = {
        GCPKG_CONAN_JSON = conanJson,
        GCPKG_CANON_JSON = canonJson,
        GCPKG_CONAN_ENV_FILE = conanEnv,
        GCPKG_CANON_ENV_FILE = canonEnv,
        CONAN_DEPS_JSON = conanJson,
        CONAN_ENV_FILE = conanEnv,
        CONAN_CANON_JSON = canonJson,
        CANON_DEPS_JSON = canonJson,
        CANON_ENV_FILE = canonEnv,
    }
    local externalConan = h.getenv("CONAN_CMD")
    if externalConan ~= "" then env.CONAN_CMD = externalConan end
    local externalCanon = h.getenv("CANON_CMD")
    if externalCanon ~= "" then env.CANON_CMD = externalCanon end

    local envLines = {
        "export GCPKG_CONAN_JSON=" .. h.shquote(conanJson),
        "export GCPKG_CANON_JSON=" .. h.shquote(canonJson),
        "# Conan inner package manager exports (`canon` compatibility alias).",
        "export CONAN_DEPS_JSON=" .. h.shquote(conanJson),
        "export CONAN_ENV_FILE=" .. h.shquote(conanEnv),
        "export CONAN_CANON_JSON=" .. h.shquote(canonJson),
        "export CANON_DEPS_JSON=" .. h.shquote(canonJson),
        "export CANON_ENV_FILE=" .. h.shquote(canonEnv),
        "export CANON_ROOT=" .. h.shquote(files.root),
        "export CANON_PROJECT_DIR=" .. h.shquote(files.project_dir),
        "export CANON_INJECT_DIR=" .. h.shquote(dir),
        "export CANON_PKG_CONFIG_PATH=" .. h.shquote(h.colon(f.pkgconfig_dirs)),
        "export CANON_PREFIX_PATH=" .. h.shquote(h.colon(f.prefixes)),
        "export CANON_INCLUDE_PATH=" .. h.shquote(h.colon(f.includes)),
        "export CANON_LIBRARY_PATH=" .. h.shquote(h.colon(f.libdirs)),
        "export CANON_BINARY_PATH=" .. h.shquote(h.colon(f.binaries)),
        "export CANON_COMPILE_COMMANDS=" .. h.shquote(files.compdb),
        "export CANON_INSTALL_PREFIX=" .. h.shquote(files.install_prefix),
        "export CANON_CPPFLAGS=\"${CPPFLAGS}\"",
        "export CANON_CFLAGS=\"${CFLAGS}\"",
        "export CANON_CXXFLAGS=\"${CXXFLAGS}\"",
        "export CANON_LDFLAGS=\"${LDFLAGS}\"",
        "export CANON_LDLIBS=\"${LDLIBS}\"",
        "export CANON_LINK_LIBRARIES=" .. h.shquote(table.concat(f.lib_args, " ")),
        ": \"${CONAN_CMD:=conan}\"",
        "export CONAN_CMD",
        ": \"${CANON_CMD:=${CONAN_CMD}}\"",
        "export CANON_CMD",
    }
    return {
        files = {
            conan = conanJson, canon = canonJson,
            conan_env = conanEnv, canon_env = canonEnv,
            conan_wrapper = conanWrap, canon_wrapper = canonWrap,
        },
        env = env,
        env_lines = envLines,
        make_vars = {
            GCPKG_CONAN_JSON = conanJson,
            GCPKG_CANON_JSON = canonJson,
        },
        inner_package_managers = { "conan", "canon" },
    }
end

function M.inject_write(ictx)
    local files, env, metadata, h = ictx.files, ictx.env, ictx.metadata, ictx.helpers
    -- Mirror GCPKG_* env keys onto CONAN_* / CANON_* for inner Conan recipes.
    local extra = {}
    for k, v in pairs(env) do
        if k:sub(1, 6) == "GCPKG_" then
            local suffix = k:sub(7)
            if not env["CONAN_" .. suffix] then extra["CONAN_" .. suffix] = v end
            if not env["CANON_" .. suffix] then extra["CANON_" .. suffix] = v end
        end
    end
    for k, v in pairs(extra) do env[k] = v end

    local conan = util.deepcopy(metadata)
    conan.inner_package_manager = "conan"
    conan.note = "Conan is an opaque inner package manager; gcpkg injects dependencies and does not rewrite conanfile.py/txt."
    conan.files = files
    conan.environment = env
    local canon = util.deepcopy(metadata)
    canon.inner_package_manager = "canon"
    canon.note = "canon is a compatibility alias for Conan; existing workspace.yaml files keep working."
    canon.files = files
    canon.environment = env
    fs.write(files.conan, json.encode(conan, true) .. "\n")
    fs.write(files.canon, json.encode(canon, true) .. "\n")
    h.write_wrapper(files.conan_env, ". " .. h.shquote(files.env) .. "\n# CONAN_* variables are exported by gcpkg-env.sh.\n")
    h.write_wrapper(files.canon_env, ". " .. h.shquote(files.env) .. "\n# CANON_* is a compatibility alias for CONAN_*.\n")
    h.write_wrapper(files.conan_wrapper, ". " .. h.shquote(files.env) .. "\n: \"${CONAN_CMD:=conan}\"\nexec $CONAN_CMD \"$@\"\n")
    h.write_wrapper(files.canon_wrapper, ". " .. h.shquote(files.env) .. "\n: \"${CANON_CMD:=${CONAN_CMD:-conan}}\"\nexec $CANON_CMD \"$@\"\n")
    return {
        executables = { files.conan_env, files.canon_env, files.conan_wrapper, files.canon_wrapper },
        extra_return = { conan = conan, canon = canon },
    }
end

function M.run_inner(ctx, opts, compdb, h)
    local files = ctx.inject.files
    local custom = (opts.commands or {}).conan or opts.conan_cmd or
                   (ctx.env or {}).CONAN_CMD or
                   (opts.commands or {}).canon or opts.canon_cmd or
                   (ctx.env or {}).CANON_CMD
    if custom then
        h.run_custom(ctx, opts, custom, compdb)
        return
    end
    if gcpkg.have("conan") then
        h.exec(ctx, { "conan", "install", ".", "--output-folder=@build@" }, opts)
        h.collect_compdb(ctx, opts, compdb)
        return
    end
    if gcpkg.have("canon") then
        h.exec(ctx, { "canon", "install" }, opts)
        h.collect_compdb(ctx, opts, compdb)
        return
    end
    error("inner Conan package manager has no command configured; set " ..
          "commands.conan / conan_cmd in workspace.yaml (or --cmd), or put a " ..
          "`conan` executable on PATH. gcpkg has already written " .. tostring(files.conan) .. ".")
end

return M
