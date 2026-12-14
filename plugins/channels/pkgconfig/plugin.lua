-- Foreign Host pkg-config Importer Channel (Boundary #2 & #47).
-- Strictly separated from `plugins/toolchain/pkgconfig` (which owns Store `.pc` generation
-- and depends on `ports/pkgconf`). This plugin ONLY imports external host `pkgconfig:<name>`
-- using explicitly declared `sys-ports/pkg-config-cli` (ZERO bare `/usr/bin/pkg-config`!).
local util = require("gcpkg.util")
local version = require("gcpkg.version")

local function parse_flags(flags)
    local includes, libdirs, libs, defines, others = {}, {}, {}, {}, {}
    local tokens = util.shellsplit(flags or "")
    local i = 1
    while i <= #tokens do
        local f = tokens[i]
        if f == "-I" and tokens[i + 1] then includes[#includes + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-I" and #f > 2 then includes[#includes + 1] = f:sub(3); i = i + 1
        elseif f == "-D" and tokens[i + 1] then defines[#defines + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-D" and #f > 2 then defines[#defines + 1] = f:sub(3); i = i + 1
        elseif f == "-L" and tokens[i + 1] then libdirs[#libdirs + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-L" and #f > 2 then libdirs[#libdirs + 1] = f:sub(3); i = i + 1
        elseif f == "-l" and tokens[i + 1] then libs[#libs + 1] = tokens[i + 1]; i = i + 2
        elseif f:sub(1, 2) == "-l" and #f > 2 then libs[#libs + 1] = f:sub(3); i = i + 1
        else others[#others + 1] = f; i = i + 1 end
    end
    return util.uniq(includes), util.uniq(libdirs), util.uniq(libs), util.uniq(defines), others
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local cli = scope:dep("sys-ports/pkg-config-cli")

        local function pc_bin()
            if cli and type(cli.bin_map) == "table" then
                if cli.bin_map["pkg-config"] then return cli.bin_map["pkg-config"] end
                if cli.bin_map.pkgconf then return cli.bin_map.pkgconf end
            end
            if cli and cli.prefix then
                for _, n in ipairs({ "pkg-config", "pkgconf" }) do
                    local cand = util.join(cli.prefix, "bin", n)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: pkg-config missing from installed sys-ports/pkg-config-cli")
        end

        local function resolve(ctx, name, opts)
            opts = opts or {}
            if type(name) ~= "string" or util.trim(name) == "" or name:match("^%-") then
                error("channels/pkgconfig: invalid package name: " .. tostring(name))
            end
            local bin = pc_bin()
            local flags, code = scope:capture({ bin, "--cflags", "--libs", "--", name }, { clean_env = true })
            if code ~= 0 then error("channels/pkgconfig: cannot resolve '" .. name .. "'") end
            local verOut, vCode = scope:capture({ bin, "--modversion", "--", name }, { clean_env = true })
            local ver = (vCode == 0 and verOut) and util.trim(verOut) or "system"
            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and ver ~= "system" and not version.satisfies(ver, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: pkgconfig '" .. name .. "' version " .. ver .. " violates " .. tostring(verRange))
            end
            local includes, libdirs, libs, defines, others = parse_flags(flags)
            return {
                scope = "system",
                portable = false,
                actual_version = ver,
                channel = { provider = "plugins/channels/pkgconfig", package = name, raw_version = ver },
                system_effects = { "pkgconfig:" .. name },
                includes = includes,
                libdirs = libdirs,
                libs = libs,
                defines = defines,
                link_flags = others,
                binaries = {},
            }
        end

        local api = { name = "pkgconfig", resolve = resolve, install = resolve, parse_flags = parse_flags }
        return {
            api = api,
            services = { channel = { pkgconfig = { name = "pkgconfig", impl = api, priority = 50 } } },
        }
    end,
}
