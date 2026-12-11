-- image-codecs-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "suites/image-codecs",
    version = "1.0.0",
    license = "Zlib",
    homepage = "https://libpng.org",
    description = "Modular umbrella bundle for image codecs (libpng, libjpeg-turbo, libwebp, libtiff, qoi, lodepng, stb-image, stb-image-write, openexr)",
    dependencies = {  },
}
