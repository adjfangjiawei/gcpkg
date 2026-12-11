-- soxr 0.1.3 -- zero-rebuild umbrella port aggregating libsoxr + libsoxr-lsr.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "soxr",
    version = "0.1.3",
    license = "LGPL-2.1",
    homepage = "https://sourceforge.net/projects/soxr/",
    description = "SoX Resampler umbrella (libsoxr + libsoxr-lsr)",
    dependencies = { "libsoxr--soxr", "libsoxr-lsr--soxr" },
}
