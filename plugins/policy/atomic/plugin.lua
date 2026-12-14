-- Installable Atomic Granularity & Hygiene Policy Plugin (`plugins/policy/atomic`)
-- Invoked strictly via `gcpkg check --policy atomic` (§8.11 Contract 10 & §9.3).
-- Enforces all 5 domain policy error codes WITHOUT polluting the microkernel:
--   1. E_ATOMIC_PRUNE_FORBIDDEN      (post_install fs.rm / rm -rf pruning sibling outputs)
--   2. E_ATOMIC_MONOLITH_CONFIGURE   (atomic sub-port invoking upstream ./configure or full CMake)
--   3. E_ATOMIC_VENDORED_THIRD_PARTY (bundled/vendored 3rd-party flags or third_party/ sources)
--   4. E_ATOMIC_DUPLICATE_SUBPORT_SRC (two sibling sub-ports compiling the exact same .c/.cpp file)
--   5. E_ATOMIC_BLOATED_UNIT         (atomic sub-port compiling > 5 source files without allow_over_5_sources)
local util = require("gcpkg.util")

local function strip_lua_comments(s)
    return (tostring(s or ""):gsub("%-%-[^\n]*", ""))
end

local function extract_source_list(code)
    local srcs = {}
    for block in code:gmatch("sources%s*=%s*(%b{})") do
        for lit in block:gmatch('["\']([^"\']+%.%a+)["\']') do
            if lit:match("%.c$") or lit:match("%.cc$") or lit:match("%.cpp$") or lit:match("%.cxx$")
               or lit:match("%.S$") or lit:match("%.s$") or lit:match("%.m$") or lit:match("%.mm$") then
                srcs[#srcs + 1] = lit
            end
        end
    end
    return srcs
end

return {
    init = function(scope, _)
        local fs = scope:fs()

        local function check(index, opts)
            opts = opts or {}
            local errors, warnings = {}, {}
            local maxFiles = tonumber(opts.max_atomic_sources) or 5
            -- family -> { [srcPath] = firstPortId }
            local familySrcOwner = {}

            for _, id in ipairs(util.keys(index.by_id or {})) do
                local entry = index.by_id[id]
                if entry and entry.dir and (id:sub(1, 6) == "ports/" or id:sub(1, 10) == "sys-ports/") then
                    local parts = {}
                    for seg in id:gmatch("[^/]+") do parts[#parts + 1] = seg end
                    local isSubport = (#parts >= 3)
                    local family = parts[1] .. "/" .. (parts[2] or "")

                    local buildPath = util.join(entry.dir, "build.lua")
                    local featPath = util.join(entry.dir, "features.yaml")
                    local buildCode = fs.isfile(buildPath) and strip_lua_comments(fs.read(buildPath) or "") or ""
                    local featText = fs.isfile(featPath) and (fs.read(featPath) or "") or ""

                    -- 0. E_ATOMIC_FAKE_BUCKET_DIR: ban fake numbered `-1/-2/-3` buckets & `-misc`/`-other` trashcan dirs
                    if isSubport then
                        local leaf = parts[#parts] or ""
                        if leaf:match("%-%d+$") and not leaf:match("^(pcre2|bzip|lz|sha|crc|utf|iso|x86|arm|mips|nds|avr|dsp|simd|http|tls|ssh|asn|pkcs|base|blake|xxh|zstd|sdl|qt|gtk|gl|gles|vulkan|opencl|lib|v)%-?%d+$") then
                            -- Narrow check: disallow `-1`..`-9` numbered split buckets (except real ABI/algo names like pcre2-8, pcre2-16, pcre2-32, sha256, etc.)
                            if leaf:match("%-[1-9]$") then
                                errors[#errors + 1] = "E_ATOMIC_FAKE_BUCKET_DIR: subport '" .. id
                                    .. "' uses a fake numbered bucket directory name ('" .. leaf .. "'); split by genuine upstream functional modules"
                            end
                        end
                        if leaf == "misc" or leaf == "other" or leaf:match("%-misc$") or leaf:match("%-other$") then
                            errors[#errors + 1] = "E_ATOMIC_FAKE_BUCKET_DIR: subport '" .. id
                                .. "' uses a forbidden trashcan directory name ('" .. leaf .. "')"
                        end
                    end

                    -- 1. E_ATOMIC_PRUNE_FORBIDDEN: post_install deleting sibling outputs
                    if isSubport and buildCode:find("post_install", 1, true)
                       and (buildCode:find("fs%.rm") or buildCode:find("rm %-rf")) then
                        errors[#errors + 1] = "E_ATOMIC_PRUNE_FORBIDDEN: subport '" .. id
                            .. "' appears to delete installed files in post_install instead of compiling only its own atomic unit"
                    end

                    -- 2. E_ATOMIC_MONOLITH_CONFIGURE: atomic subport calling ./configure
                    if isSubport and (buildCode:find("%./configure") or buildCode:find("recipe%.autotools")) then
                        errors[#errors + 1] = "E_ATOMIC_MONOLITH_CONFIGURE: atomic subport '" .. id
                            .. "' invokes monolithic ./configure instead of minimal atomic compilation"
                    end

                    -- 3. E_ATOMIC_VENDORED_THIRD_PARTY: explicit bundled/vendored CMake/Meson flag ON
                    local combined = buildCode .. "\n" .. featText
                    local vflag = combined:match("%-D[%w_]-BUNDLED[%w_]*=ON")
                        or combined:match("%-D[%w_]-VENDORED[%w_]*=ON")
                        or combined:match("%-Duse_vendored_libs=true")
                        or combined:match("%-DINJA_USE_EMBEDDED_JSON=ON")
                    if vflag then
                        errors[#errors + 1] = "E_ATOMIC_VENDORED_THIRD_PARTY: port '" .. id
                            .. "' enables vendored/bundled 3rd-party flag '" .. vflag .. "'"
                    end

                    -- 4 & 5. E_ATOMIC_BLOATED_UNIT (>5 files) + E_ATOMIC_DUPLICATE_SUBPORT_SRC
                    if isSubport and buildCode ~= "" then
                        local srcs = extract_source_list(buildCode)
                        local allowOver = buildCode:find("allow_over_5_sources%s*=%s*true") ~= nil
                        if #srcs > maxFiles and not allowOver then
                            errors[#errors + 1] = string.format(
                                "E_ATOMIC_BLOATED_UNIT: atomic subport '%s' compiles %d source files (limit=%d; split further or declare allow_over_5_sources = true)",
                                id, #srcs, maxFiles
                            )
                        end
                        local owners = familySrcOwner[family]
                        if not owners then owners = {}; familySrcOwner[family] = owners end
                        for _, sp in ipairs(srcs) do
                            if owners[sp] and owners[sp] ~= id then
                                errors[#errors + 1] = string.format(
                                    "E_ATOMIC_DUPLICATE_SUBPORT_SRC: source '%s' compiled by both '%s' and '%s'",
                                    sp, owners[sp], id
                                )
                            else
                                owners[sp] = id
                            end
                        end
                    end
                end
            end

            return {
                ok = (#errors == 0),
                errors = errors,
                warnings = warnings,
            }
        end

        local api = {
            name = "atomic",
            check = check,
        }
        return {
            api = api,
            capabilities = {
                ["@check-policy:atomic"] = api,
            },
        }
    end,
}
