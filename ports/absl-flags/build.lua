-- absl-flags 20240722.0 -- atomic Abseil flags component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local triplet = require("gcpkg.triplet")

local function flag(v)
    local s = triplet.scalar(v)
    return (s ~= "" and s ~= "0") and "TRUE" or "FALSE"
end

return recipe.cmake {
    name = "absl-flags",
    version = "20240722.0",
    license = "Apache-2.0",
    homepage = "https://abseil.io",
    description = "Abseil atomic flags command-line flag parsing library",
    source = {
        url = "https://codeload.github.com/abseil/abseil-cpp/tar.gz/refs/tags/20240722.0",
        strip = 1,
    },
    dependencies = { "absl-base", "absl-strings", "absl-synchronization", "absl-container" },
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
        -- Isolate prefix: keep ONLY absl-flags's own libraries and include/absl/flags headers
        local keep = { ["libabsl_flags_usage.a"] = true, ["libabsl_flags_usage.so"] = true, ["libabsl_flags_parse.a"] = true, ["libabsl_flags_parse.so"] = true, ["libabsl_flags_reflection.a"] = true, ["libabsl_flags_reflection.so"] = true, ["libabsl_flags_internal.a"] = true, ["libabsl_flags_internal.so"] = true, ["libabsl_flags_config.a"] = true, ["libabsl_flags_config.so"] = true, ["libabsl_flags_marshalling.a"] = true, ["libabsl_flags_marshalling.so"] = true, ["libabsl_flags_commandlineflag.a"] = true, ["libabsl_flags_commandlineflag.so"] = true, ["libabsl_flags_commandlineflag_internal.a"] = true, ["libabsl_flags_commandlineflag_internal.so"] = true, ["libabsl_flags_private_handle_accessor.a"] = true, ["libabsl_flags_private_handle_accessor.so"] = true, ["libabsl_flags_program_name.a"] = true, ["libabsl_flags_program_name.so"] = true, ["libabsl_flags_usage_internal.a"] = true, ["libabsl_flags_usage_internal.so"] = true }
        local libdir = util.join(ctx.prefix, "lib")
        for _, f in ipairs(fs.listdir(libdir) or {}) do
            local base = f:gsub("%.so%..*$", ".so")
            if (f:match("^libabsl_.*%.a$") or f:match("^libabsl_.*%.so")) and not keep[base] then
                fs.rm(util.join(libdir, f))
            end
        end
        for _, h in ipairs({ "meta", "algorithm", "memory", "cleanup", "utility", "functional", "base", "numeric", "types", "strings", "time", "crc", "debugging", "synchronization", "profiling", "hash", "container", "random", "status", "log" }) do
            fs.rm(util.join(ctx.prefix, "include", "absl", h))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "absl_flags_usage", "absl_flags_parse", "absl_flags_reflection", "absl_flags_internal", "absl_flags_config", "absl_flags_marshalling", "absl_flags_commandlineflag", "absl_flags_commandlineflag_internal", "absl_flags_private_handle_accessor", "absl_flags_program_name", "absl_flags_usage_internal" },
        binaries = {},
    },
}
