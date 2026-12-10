-- absl-hash 20240722.0 -- atomic Abseil hash component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local triplet = require("gcpkg.triplet")

local function flag(v)
    local s = triplet.scalar(v)
    return (s ~= "" and s ~= "0") and "TRUE" or "FALSE"
end

return recipe.cmake {
    name = "absl-hash",
    version = "20240722.0",
    license = "Apache-2.0",
    homepage = "https://abseil.io",
    description = "Abseil atomic hash library (absl::Hash, CityHash, LowLevelHash)",
    source = {
        url = "https://codeload.github.com/abseil/abseil-cpp/tar.gz/refs/tags/20240722.0",
        strip = 1,
    },
    dependencies = { "absl-base", "absl-strings", "absl-types", "absl-functional" },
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
        -- Isolate prefix: keep ONLY absl-hash's own libraries and include/absl/hash headers
        local keep = { ["libabsl_hash.a"] = true, ["libabsl_hash.so"] = true, ["libabsl_city.a"] = true, ["libabsl_city.so"] = true, ["libabsl_low_level_hash.a"] = true, ["libabsl_low_level_hash.so"] = true }
        local libdir = util.join(ctx.prefix, "lib")
        for _, f in ipairs(fs.listdir(libdir) or {}) do
            local base = f:gsub("%.so%..*$", ".so")
            if (f:match("^libabsl_.*%.a$") or f:match("^libabsl_.*%.so")) and not keep[base] then
                fs.rm(util.join(libdir, f))
            end
        end
        for _, h in ipairs({ "meta", "algorithm", "memory", "cleanup", "utility", "functional", "base", "numeric", "types", "strings", "time", "crc", "debugging", "synchronization", "profiling", "container", "random", "status", "flags", "log" }) do
            fs.rm(util.join(ctx.prefix, "include", "absl", h))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "absl_hash", "absl_city", "absl_low_level_hash" },
        binaries = {},
    },
}
