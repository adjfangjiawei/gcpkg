-- Install channel plugin: vcpkg
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local execMod = require("gcpkg.exec")
local _cmeta = require("gcpkg.channels").channel_meta()

local M = { name = _cmeta.name or "vcpkg", kind = _cmeta.kind or "foreign" }

local function nonempty_env(k)
    local v = gcpkg.sys.getenv(k)
    if type(v) == "string" and v ~= "" then return v end
    return nil
end

local function default_triplet()
    local osName = gcpkg.sys.os()
    local arch = gcpkg.sys.arch()
    local am = _cmeta.arch_map or {}
    local om = _cmeta.os_suffix_map or {}
    local a = am[arch] or am.default or "x64"
    local o = om[osName] or om.default or "linux"
    return a .. "-" .. o
end

local function parse_flags(flags, includes, libdirs, libs, defines, others)
    local tokens = util.shellsplit(flags or "")
    local i = 1
    while i <= #tokens do
        local f = tokens[i]
        if f == "-I" and tokens[i + 1] then
            includes[#includes + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-I" and #f > 2 then
            includes[#includes + 1] = f:sub(3); i = i + 1
        elseif f == "-D" and tokens[i + 1] then
            defines[#defines + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-D" and #f > 2 then
            defines[#defines + 1] = f:sub(3); i = i + 1
        elseif f == "-L" and tokens[i + 1] then
            libdirs[#libdirs + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-L" and #f > 2 then
            libdirs[#libdirs + 1] = f:sub(3); i = i + 1
        elseif f == "-l" and tokens[i + 1] then
            libs[#libs + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-l" and #f > 2 then
            libs[#libs + 1] = f:sub(3); i = i + 1
        else
            others[#others + 1] = f; i = i + 1
        end
    end
end

function M.probe()
    local root = nonempty_env("VCPKG_ROOT")
    if not root then return false, "VCPKG_ROOT is unset" end
    if not fs.isdir(root) then return false, "VCPKG_ROOT directory does not exist: " .. root end
    return true, root
end

function M.resolve(name, cfg)
    if type(name) ~= "string" or util.trim(name) == "" or name:match("^%-") or name:match("[%c%s]") then
        error("vcpkg channel: invalid package name: " .. tostring(name))
    end
    local root = nonempty_env("VCPKG_ROOT")
    if not root then
        error("vcpkg channel requires VCPKG_ROOT")
    end
    local pkgName, explicitTriplet = name:match("^([^:]+):(.+)$")
    pkgName = pkgName or name
    local triplet = explicitTriplet or nonempty_env("VCPKG_DEFAULT_TRIPLET") or default_triplet()
    local base = util.join(root:gsub("\\", "/"), "installed", triplet)
    if not fs.isdir(base) then
        error("vcpkg installed tree not found: " .. base)
    end
    local includes = fs.isdir(util.join(base, "include")) and { util.join(base, "include") } or {}
    local libdirs = fs.isdir(util.join(base, "lib")) and { util.join(base, "lib") } or {}
    local binaries = fs.isdir(util.join(base, "bin")) and { util.join(base, "bin") } or {}
    local libs, defines, others = {}, {}, {}

    local pcDirs = {}
    for _, rel in ipairs({ util.join(base, "lib", "pkgconfig"), util.join(base, "share", "pkgconfig") }) do
        if fs.isdir(rel) then pcDirs[#pcDirs + 1] = rel end
    end
    local foundPkg = false
    if execMod.have("pkg-config") and #pcDirs > 0 then
        local sep = (gcpkg.sys.os() == "windows") and ";" or ":"
        local pcStr = table.concat(pcDirs, sep)
        local env = util.merge(cfg and cfg.env or {}, { PKG_CONFIG_LIBDIR = pcStr, PKG_CONFIG_PATH = pcStr })
        local flags, code = execMod.capture(
            { "pkg-config", "--cflags", "--libs", "--", pkgName },
            { env = env, toolchain = false }
        )
        if code == 0 and flags and flags ~= "" then
            foundPkg = true
            parse_flags(flags, includes, libdirs, libs, defines, others)
        end
    end
    if not foundPkg then
        -- Verify the package actually exists in the vcpkg installed tree.
        local shareDir = util.join(base, "share", pkgName)
        if not fs.isdir(shareDir) then
            local infoDir = util.join(root:gsub("\\", "/"), "installed", "vcpkg", "info")
            local matched = false
            local prefixPat = "^" .. pkgName:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1") .. "_"
            for _, f in ipairs(fs.listdir(infoDir) or {}) do
                if f:match(prefixPat) then matched = true; break end
            end
            if not matched then
                error("vcpkg package '" .. pkgName .. "' not found under " .. base)
            end
        end
    end
    return {
        schema = 1,
        external = true,
        name = "vcpkg:" .. name,
        key = "vcpkg-" .. name:gsub("[^%w%._%-]", "_"),
        version = triplet,
        prefix = base,
        scope = "system",
        system_effects = { "vcpkg:" .. name },
        relocation = { strategy = "reinstall", needs_patchelf = false, needs_prefix_rewrite = false, elf_count = 0 },
        includes = util.uniq(includes),
        libdirs = util.uniq(libdirs),
        libs = util.uniq(libs),
        defines = util.uniq(defines),
        link_flags = others,
        binaries = util.uniq(binaries),
        deps = {}, features = {}, provides = {},
    }
end

return M
