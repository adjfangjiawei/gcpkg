-- libdraco 1.5.7 -- atomic Draco 3D mesh & point-cloud compression library (no CLI tools).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

return recipe.cmake {
    name = "draco--google/lib",
    version = "1.5.7",
    license = "Apache-2.0",
    homepage = "https://google.github.io/draco/",
    description = "Atomic Draco 3D geometric mesh and point-cloud compression library (libdraco)",
    source = {
        url = "https://codeload.github.com/google/draco/tar.gz/refs/tags/1.5.7",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    pre_build = function(ctx)
        -- Disable CLI executable targets so libdraco builds only the library.
        local cm = ctx.src .. "/CMakeLists.txt"
        local text = fs.read(cm)
        if text and not text:find("gcpkg_libdraco_no_tools", 1, true) then
            local patched = text:gsub(
                "# Draco app targets%..-#%s*draco_setup_install_target",
                "# gcpkg_libdraco_no_tools\n  draco_setup_install_target",
                1)
            if patched == text then
                patched = text:gsub(
                    "# Draco app targets%..-draco_setup_install_target%(%)",
                    "# gcpkg_libdraco_no_tools\n  draco_setup_install_target()",
                    1)
            end
            fs.write(cm, patched)
        end
        local inst = ctx.src .. "/cmake/draco_install.cmake"
        local itext = fs.read(inst)
        if itext and not itext:find("gcpkg_libdraco_no_tools", 1, true) then
            local ipatched = itext
                :gsub('install%(TARGETS draco_decoder DESTINATION "%${bin_path}"%)',
                      '# gcpkg_libdraco_no_tools: draco_decoder moved to draco-tools')
                :gsub('install%(TARGETS draco_encoder DESTINATION "%${bin_path}"%)',
                      '# gcpkg_libdraco_no_tools: draco_encoder moved to draco-tools')
            fs.write(inst, ipatched)
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "draco" },
        binaries = {},
    },
}
