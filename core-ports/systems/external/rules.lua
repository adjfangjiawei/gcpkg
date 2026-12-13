-- Adapter for vendor / proprietary SDKs that cannot be downloaded anonymously:
-- login-walled archives, licence-gated bundles, multi-GB .run installers, or
-- a toolkit already installed on the machine (CUDA, CANN, Video Codec SDK,
-- Dahua PlaySDK, ...).
--
-- The port is a normal gcpkg port: it has a name, a version, dependencies,
-- features.yaml and a manifest. Only two things differ:
--   * `source` is a FUNCTION, so net.prepare() validates the SDK at INSTALL
--     time. `gcpkg check` / `graph` / `ports` / `externals` stay purely static
--     and work on a machine that has none of the SDKs installed.
--   * `build` exports the SDK's include/lib/bin directories instead of
--     compiling anything (binary SDKs have no translation units -> 0 compdb
--     entries, exactly like the data-only fontutil / xcb-proto ports).
--
-- Nothing is copied into the store and the upstream SDK is never modified.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

local function resolve(sdk)
    for _, e in ipairs(util.concat({ sdk.env }, sdk.alt_env or {})) do
        local v = gcpkg.sys.getenv(e)
        if v and v ~= "" then
            return v, e
        end
    end
    local fallback = sdk.default
    if type(fallback) == "function" then
        local ok, value = pcall(fallback, sdk)
        fallback = ok and value or nil
    end
    return fallback, sdk.env
end

local function hint(sdk)
    local out = "set " .. tostring(sdk.env) .. "=/path/to/sdk"
    if sdk.installer then out = out .. "; install: " .. sdk.installer end
    if sdk.url then out = out .. "  (download: " .. sdk.url .. ")" end
    return out
end

-- Build the port table. `spec.sdk` is also exposed verbatim so
-- `gcpkg externals` can print every required environment variable offline.
function M.declare(spec)
    local sdk = spec.sdk or {}
    assert(sdk.env, "external port needs sdk.env")
    local p = {
        name = spec.name,
        version = spec.version,
        description = spec.description,
        license = spec.license,
        homepage = spec.homepage,
        scope = spec.scope or "system",
        system_effects = spec.system_effects or { "host-sdk:" .. tostring(sdk.env) },
        sdk = sdk,
        dependencies = spec.dependencies,
    }

    -- Called by net.prepare() only during `gcpkg install`.
    p.source = function(o)
        local pname = p.name or spec.name or "external-sdk"
        local root = resolve(sdk)
        if not root or not fs.isdir(root) then
            error(string.format("external SDK %s not found (%s); %s",
                pname, tostring(root), hint(sdk)))
        end
        for _, probe in ipairs(sdk.probe or {}) do
            if not fs.isfile(util.join(root, probe)) then
                gcpkg.log.warn("  " .. pname .. ": expected " .. probe ..
                    " under " .. root .. " (SDK layout differs; continuing)")
            end
        end
        -- Stable path for the build hook even when the SDK moves later.
        fs.write(util.join(o.dir, ".gcpkg-sdk-root"), root)
    end

    p.build = function(ctx)
        -- Project option `sdk_home` / `dir` wins over env vars, which win over
        -- the marker written by an earlier install.
        local root = (ctx.option and ctx.option("sdk_home"))
                     or (ctx.options and ctx.options.source and ctx.options.source.dir)
        if not root or root == "" then
            root = resolve(sdk)
        end
        if not root or not fs.isdir(root) then
            local marker = util.join(ctx.src, ".gcpkg-sdk-root")
            root = fs.isfile(marker) and fs.read(marker) or nil
        end
        if type(root) == "string" then
            root = root:gsub("^%s+", ""):gsub("%s+$", "")
        end
        if not root or root == "" or not fs.isdir(root) then
            error("external SDK " .. tostring(ctx.name or p.name or spec.name) .. " not found; " .. hint(sdk))
        end
        local function paths(list)
            if type(list) == "function" then
                local okL, val = pcall(list, root, ctx)
                list = (okL and type(val) == "table") and val or {}
            end
            local out = {}
            for _, rel in ipairs(list or {}) do
                if type(rel) == "string" and rel ~= "" then
                    local full = util.isabs(rel) and rel or util.join(root, rel)
                    if fs.isdir(full) then
                        out[#out + 1] = full
                    end
                end
            end
            return util.uniq(out)
        end
        -- Vendors that DO ship something compilable can opt in here; the
        -- compiler wrapper and all dependency env vars are already in ctx.
        if spec.build_hook then
            spec.build_hook(ctx, root)
        end
        return {
            includes = paths(sdk.includes),
            libdirs = paths(sdk.libdirs),
            libs = sdk.libs or {},
            binaries = paths(sdk.binaries),
            defines = sdk.defines or {},
            link_flags = sdk.link_flags or {},
        }
    end
    return p
end

function M.all()
    error("systems/external is a vendor SDK adapter; define ports via `require(\"gcpkg.build.external\").declare({ sdk = ... })`")
end

return M
