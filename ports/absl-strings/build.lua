-- absl-strings 20240722.0 -- atomic Abseil strings component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local triplet = require("gcpkg.triplet")

local function flag(v)
    local s = triplet.scalar(v)
    return (s ~= "" and s ~= "0") and "TRUE" or "FALSE"
end

return recipe.cmake {
    name = "absl-strings",
    version = "20240722.0",
    license = "Apache-2.0",
    homepage = "https://abseil.io",
    description = "Abseil atomic strings library (StrCat, StrSplit, StrFormat, Cord, string_view)",
    source = {
        url = "https://codeload.github.com/abseil/abseil-cpp/tar.gz/refs/tags/20240722.0",
        strip = 1,
    },
    dependencies = { "absl-base", "absl-numeric", "absl-types", "absl-memory" },
    cmake = {
        generator = "Ninja",
        defines = function(ctx)
            local f = triplet.facts()
            return {
                ABSL_INTERNAL_AT_LEAST_CXX17 = flag(f.cxx17_capable),
                ABSL_INTERNAL_AT_LEAST_CXX20 = flag(f.cxx20_capable),
            }
        end,
    },
    post_install = function(ctx)
        -- Isolate prefix: keep ONLY absl-strings's own libraries and include/absl/strings headers
        local keep = { ["libabsl_strings.a"] = true, ["libabsl_strings.so"] = true, ["libabsl_strings_internal.a"] = true, ["libabsl_strings_internal.so"] = true, ["libabsl_string_view.a"] = true, ["libabsl_string_view.so"] = true, ["libabsl_str_format_internal.a"] = true, ["libabsl_str_format_internal.so"] = true, ["libabsl_cord.a"] = true, ["libabsl_cord.so"] = true, ["libabsl_cord_internal.a"] = true, ["libabsl_cord_internal.so"] = true, ["libabsl_cordz_info.a"] = true, ["libabsl_cordz_info.so"] = true, ["libabsl_cordz_handle.a"] = true, ["libabsl_cordz_handle.so"] = true, ["libabsl_cordz_functions.a"] = true, ["libabsl_cordz_functions.so"] = true }
        local libdir = util.join(ctx.prefix, "lib")
        for _, f in ipairs(fs.listdir(libdir) or {}) do
            local base = f:gsub("%.so%..*$", ".so")
            if (f:match("^libabsl_.*%.a$") or f:match("^libabsl_.*%.so")) and not keep[base] then
                fs.rm(util.join(libdir, f))
            end
        end
        for _, h in ipairs({ "meta", "algorithm", "memory", "cleanup", "utility", "functional", "base", "numeric", "types", "time", "crc", "debugging", "synchronization", "profiling", "hash", "container", "random", "status", "flags", "log" }) do
            fs.rm(util.join(ctx.prefix, "include", "absl", h))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "absl_strings", "absl_strings_internal", "absl_string_view", "absl_str_format_internal", "absl_cord", "absl_cord_internal", "absl_cordz_info", "absl_cordz_handle", "absl_cordz_functions" },
        binaries = {},
    },
}
