-- absl-random 20240722.0 -- atomic Abseil random component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local triplet = require("gcpkg.triplet")

local function flag(v)
    local s = triplet.scalar(v)
    return (s ~= "" and s ~= "0") and "TRUE" or "FALSE"
end

return recipe.cmake {
    name = "absl-random",
    version = "20240722.0",
    license = "Apache-2.0",
    homepage = "https://abseil.io",
    description = "Abseil atomic random number generation library (BitGen, distributions)",
    source = {
        url = "https://codeload.github.com/abseil/abseil-cpp/tar.gz/refs/tags/20240722.0",
        strip = 1,
    },
    dependencies = { "absl-base", "absl-strings", "absl-types" },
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
        -- Isolate prefix: keep ONLY absl-random's own libraries and include/absl/random headers
        local keep = { ["libabsl_random_distributions.a"] = true, ["libabsl_random_distributions.so"] = true, ["libabsl_random_seed_sequences.a"] = true, ["libabsl_random_seed_sequences.so"] = true, ["libabsl_random_internal_pool_urbg.a"] = true, ["libabsl_random_internal_pool_urbg.so"] = true, ["libabsl_random_internal_randen.a"] = true, ["libabsl_random_internal_randen.so"] = true, ["libabsl_random_internal_randen_hwaes.a"] = true, ["libabsl_random_internal_randen_hwaes.so"] = true, ["libabsl_random_internal_randen_hwaes_impl.a"] = true, ["libabsl_random_internal_randen_hwaes_impl.so"] = true, ["libabsl_random_internal_randen_slow.a"] = true, ["libabsl_random_internal_randen_slow.so"] = true, ["libabsl_random_internal_platform.a"] = true, ["libabsl_random_internal_platform.so"] = true, ["libabsl_random_internal_seed_material.a"] = true, ["libabsl_random_internal_seed_material.so"] = true, ["libabsl_random_seed_gen_exception.a"] = true, ["libabsl_random_seed_gen_exception.so"] = true }
        local libdir = util.join(ctx.prefix, "lib")
        for _, f in ipairs(fs.listdir(libdir) or {}) do
            local base = f:gsub("%.so%..*$", ".so")
            if (f:match("^libabsl_.*%.a$") or f:match("^libabsl_.*%.so")) and not keep[base] then
                fs.rm(util.join(libdir, f))
            end
        end
        for _, h in ipairs({ "meta", "algorithm", "memory", "cleanup", "utility", "functional", "base", "numeric", "types", "strings", "time", "crc", "debugging", "synchronization", "profiling", "hash", "container", "status", "flags", "log" }) do
            fs.rm(util.join(ctx.prefix, "include", "absl", h))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "absl_random_distributions", "absl_random_seed_sequences", "absl_random_internal_pool_urbg", "absl_random_internal_randen", "absl_random_internal_randen_hwaes", "absl_random_internal_randen_hwaes_impl", "absl_random_internal_randen_slow", "absl_random_internal_platform", "absl_random_internal_seed_material", "absl_random_seed_gen_exception" },
        binaries = {},
    },
}
