-- dr-libs master -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "dr-libs--mackron",
    version = "master",
    license = "MIT-0 OR Unlicense",
    homepage = "https://github.com/mackron/dr_libs",
    description = "Umbrella bundle for dr_libs audio codecs (dr-wav, dr-mp3, dr-flac)",
    dependencies = {  },
}
