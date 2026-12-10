-- opencv-suite 4.10.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "opencv-suite",
    version = "4.10.0",
    license = "Apache-2.0",
    homepage = "https://opencv.org",
    description = "Modular umbrella bundle for selecting individual OpenCV atomic modules",
    dependencies = { "opencv-core" },
}
