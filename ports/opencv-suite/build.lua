-- opencv-suite 4.10.0 -- umbrella meta-port composing all 16 atomic OpenCV module ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "opencv-suite",
    version = "4.10.0",
    license = "Apache-2.0",
    homepage = "https://opencv.org",
    description = "Modular OpenCV umbrella meta-port composing all 16 atomic opencv-* module ports",
    dependencies = { "opencv-core" },
}
