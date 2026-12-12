-- libpocketpy 2.2.0 -- atomic PocketPy C11 embeddable Python 3.x interpreter library.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    cmake = { defines = {} },
    pre_build = function(ctx)
        -- Upstream CMakeLists.txt defines no install() rules; append clean install targets.
        local cm = util.join(ctx.src, "CMakeLists.txt")
        local txt = fs.read(cm)
        if txt and not txt:find("install(TARGETS ${PROJECT_NAME}", 1, true) then
            local addon = [[

include(GNUInstallDirs)
install(TARGETS ${PROJECT_NAME}
    ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)
install(DIRECTORY ${CMAKE_CURRENT_LIST_DIR}/include/
    DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}
)
]]
            fs.write(cm, txt .. addon)
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "pocketpy" },
        link_flags = { "-lm", "-ldl" },
        binaries = {},
    },
}
