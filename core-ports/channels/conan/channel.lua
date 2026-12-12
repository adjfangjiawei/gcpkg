-- Install channel plugin: conan
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local json = require("gcpkg.json")
local execMod = require("gcpkg.exec")

local M = { name = "conan", kind = "foreign" }

local function nonEmpty(v)
    if type(v) == "string" then
        return util.trim(v) ~= "" and v or nil
    elseif type(v) == "table" then
        return #v > 0 and v or nil
    end
    return nil
end

function M.probe()
    if execMod.have("conan") then
        local out, code = execMod.capture({ "conan", "--version" }, { toolchain = false })
        if code == 0 then return true, (out or ""):gsub("%s+$", "") end
    end
    return false, "conan not found"
end

function M.resolve(ref, cfg)
    if type(ref) ~= "string" or util.trim(ref) == "" or ref:match("^%-") or ref:match("[%c%s]") then
        error("conan channel: invalid package reference: " .. tostring(ref))
    end
    local ok, detail = M.probe()
    if not ok then error("conan channel unavailable: " .. tostring(detail)) end
    local out, code = execMod.capture(
        { "conan", "cache", "path", ref },
        { env = cfg and cfg.env, toolchain = false }
    )
    if code ~= 0 or not out or util.trim(out) == "" then
        error("conan cannot locate cached package '" .. ref .. "' (run `conan install --requires=" .. ref .. "` first)")
    end
    local pfx = util.trim(out:match("[^\r\n]+") or "")
    if pfx == "" or not fs.isdir(pfx) then
        error("conan returned non-existent cache directory for '" .. ref .. "': " .. tostring(pfx))
    end
    local inc = util.join(pfx, "include")
    local lib = util.join(pfx, "lib")
    local bin = util.join(pfx, "bin")
    return {
        schema = 1,
        external = true,
        name = "conan:" .. ref,
        key = "conan-" .. ref:gsub("[^%w%._%-]", "_"),
        version = ref:match("/([^@#:%s]+)") or "conan",
        prefix = pfx,
        scope = "system",
        system_effects = { "conan:" .. ref },
        relocation = { strategy = "reinstall", needs_patchelf = false, needs_prefix_rewrite = false, elf_count = 0 },
        includes = fs.isdir(inc) and { inc } or {},
        libdirs = fs.isdir(lib) and { lib } or {},
        binaries = fs.isdir(bin) and { bin } or {},
        libs = {}, defines = {}, link_flags = {},
        deps = {}, features = {}, provides = {},
    }
end

-- Dependency injection plugin hooks for Conan (with `canon` compatibility alias),
-- invoked generically by `lua/gcpkg/inject.lua`.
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

    local pkgCfgStr = h.shquote(h.colon(f.pkgconfig_dirs))
    local pfxStr = h.shquote(h.colon(f.prefixes))
    local incStr = h.shquote(h.colon(f.includes))
    local libStr = h.shquote(h.colon(f.libdirs))
    local binStr = h.shquote(h.colon(f.binaries))
    local linkStr = h.shquote(table.concat(f.lib_args, " "))
    local envLines = {
        "export GCPKG_CONAN_JSON=" .. h.shquote(conanJson),
        "export GCPKG_CANON_JSON=" .. h.shquote(canonJson),
        "export GCPKG_CONAN_ENV_FILE=" .. h.shquote(conanEnv),
        "export GCPKG_CANON_ENV_FILE=" .. h.shquote(canonEnv),
        "# Conan inner package manager exports (`canon` compatibility alias).",
        "export CONAN_DEPS_JSON=" .. h.shquote(conanJson),
        "export CONAN_ENV_FILE=" .. h.shquote(conanEnv),
        "export CONAN_CANON_JSON=" .. h.shquote(canonJson),
        "export CONAN_ROOT=" .. h.shquote(files.root),
        "export CONAN_PROJECT_DIR=" .. h.shquote(files.project_dir),
        "export CONAN_INJECT_DIR=" .. h.shquote(dir),
        "export CONAN_PKG_CONFIG_PATH=" .. pkgCfgStr,
        "export CONAN_PREFIX_PATH=" .. pfxStr,
        "export CONAN_INCLUDE_PATH=" .. incStr,
        "export CONAN_LIBRARY_PATH=" .. libStr,
        "export CONAN_BINARY_PATH=" .. binStr,
        "export CONAN_COMPILE_COMMANDS=" .. h.shquote(files.compdb),
        "export CONAN_INSTALL_PREFIX=" .. h.shquote(files.install_prefix),
        "export CONAN_CPPFLAGS=\"${CPPFLAGS}\"",
        "export CONAN_CFLAGS=\"${CFLAGS}\"",
        "export CONAN_CXXFLAGS=\"${CXXFLAGS}\"",
        "export CONAN_LDFLAGS=\"${LDFLAGS}\"",
        "export CONAN_LDLIBS=\"${LDLIBS}\"",
        "export CONAN_LINK_LIBRARIES=" .. linkStr,
        "export CANON_DEPS_JSON=" .. h.shquote(canonJson),
        "export CANON_ENV_FILE=" .. h.shquote(canonEnv),
        "export CANON_ROOT=" .. h.shquote(files.root),
        "export CANON_PROJECT_DIR=" .. h.shquote(files.project_dir),
        "export CANON_INJECT_DIR=" .. h.shquote(dir),
        "export CANON_PKG_CONFIG_PATH=" .. pkgCfgStr,
        "export CANON_PREFIX_PATH=" .. pfxStr,
        "export CANON_INCLUDE_PATH=" .. incStr,
        "export CANON_LIBRARY_PATH=" .. libStr,
        "export CANON_BINARY_PATH=" .. binStr,
        "export CANON_COMPILE_COMMANDS=" .. h.shquote(files.compdb),
        "export CANON_INSTALL_PREFIX=" .. h.shquote(files.install_prefix),
        "export CANON_CPPFLAGS=\"${CPPFLAGS}\"",
        "export CANON_CFLAGS=\"${CFLAGS}\"",
        "export CANON_CXXFLAGS=\"${CXXFLAGS}\"",
        "export CANON_LDFLAGS=\"${LDFLAGS}\"",
        "export CANON_LDLIBS=\"${LDLIBS}\"",
        "export CANON_LINK_LIBRARIES=" .. linkStr,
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
    -- Mirror non-Conan/Canon GCPKG_* keys onto a local copy for the JSON manifests
    -- without mutating shared `ictx.env` or generating bogus CONAN_CONAN_* keys.
    local mirroredEnv = util.deepcopy(env or {})
    for k, v in pairs(env or {}) do
        if k:sub(1, 6) == "GCPKG_" then
            local suffix = k:sub(7)
            if not suffix:match("^CONAN_") and not suffix:match("^CANON_") then
                if not mirroredEnv["CONAN_" .. suffix] then mirroredEnv["CONAN_" .. suffix] = v end
                if not mirroredEnv["CANON_" .. suffix] then mirroredEnv["CANON_" .. suffix] = v end
            end
        end
    end

    local conan = util.deepcopy(metadata)
    conan.inner_package_manager = "conan"
    conan.note = "Conan is an opaque inner package manager; gcpkg injects dependencies and does not rewrite conanfile.py/txt."
    conan.files = files
    conan.environment = mirroredEnv
    local canon = util.deepcopy(metadata)
    canon.inner_package_manager = "canon"
    canon.note = "canon is a compatibility alias for Conan; existing workspace.yaml files keep working."
    canon.files = files
    canon.environment = mirroredEnv
    fs.write(files.conan, json.encode(conan, true) .. "\n")
    fs.write(files.canon, json.encode(canon, true) .. "\n")
    h.write_wrapper(files.conan_env, ". " .. h.shquote(files.env) .. "\n# CONAN_* variables are exported by gcpkg-env.sh.\n")
    h.write_wrapper(files.canon_env, ". " .. h.shquote(files.env) .. "\n# CANON_* is a compatibility alias for CONAN_*.\n")
    h.write_wrapper(files.conan_wrapper, "set -f\n. " .. h.shquote(files.env) .. "\n: \"${CONAN_CMD:=conan}\"\nexec $CONAN_CMD \"$@\"\n")
    h.write_wrapper(files.canon_wrapper, "set -f\n. " .. h.shquote(files.env) .. "\n: \"${CANON_CMD:=${CONAN_CMD:-conan}}\"\nexec $CANON_CMD \"$@\"\n")
    return {
        executables = { files.conan_env, files.canon_env, files.conan_wrapper, files.canon_wrapper },
        extra_return = { conan = conan, canon = canon },
    }
end

function M.run_inner(ctx, opts, compdb, h)
    opts = opts or {}
    local files = (ctx and ctx.inject and ctx.inject.files) or {}
    local cmds = opts.commands or {}
    local env = (ctx and ctx.env) or {}
    local custom = nonEmpty(cmds.conan) or nonEmpty(opts.conan_cmd) or
                   nonEmpty(env.CONAN_CMD) or
                   nonEmpty(cmds.canon) or nonEmpty(opts.canon_cmd) or
                   nonEmpty(env.CANON_CMD)
    if custom then
        h.run_custom(ctx, opts, custom, compdb)
        return
    end
    if execMod.have("conan") then
        h.exec(ctx, { "conan", "install", ".", "--output-folder=@build@" }, opts)
        h.collect_compdb(ctx, opts, compdb)
        return
    end
    if execMod.have("canon") then
        h.exec(ctx, { "canon", "install" }, opts)
        h.collect_compdb(ctx, opts, compdb)
        return
    end
    error("inner Conan package manager has no command configured; set " ..
          "commands.conan / conan_cmd in workspace.yaml (or --cmd), or put a " ..
          "`conan` executable on PATH. gcpkg has already written " .. tostring(files.conan or "gcpkg-conan.json") .. ".")
end

return M
