-- llvm-tablegen 19.1.7 -- atomic LLVM component port (LLVMTableGen).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local fs = require("gcpkg.fs")
        local util = require("gcpkg.util")
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMTableGen",
            subdir = "lib/TableGen",
            headers = { "llvm/TableGen" },
            dep_libs = { { dep = "llvm/support", lib = "LLVMSupport" }, { dep = "llvm/demangle", lib = "LLVMDemangle" } },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
        -- Also build the minimal llvm-min-tblgen host tool (for TargetParser .inc generation)
        local cmakeFile = util.join(ctx.src, "CMakeLists.txt")
        local existing = fs.read(cmakeFile) or ""
        local tblgenTool = [[

add_executable(llvm-min-tblgen
  utils/TableGen/TableGen.cpp
  utils/TableGen/ARMTargetDefEmitter.cpp
  utils/TableGen/RISCVTargetDefEmitter.cpp
)
target_include_directories(llvm-min-tblgen PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(llvm-min-tblgen PRIVATE LLVMTableGen)
install(TARGETS llvm-min-tblgen RUNTIME DESTINATION bin)
]]
        fs.write(cmakeFile, existing .. tblgenTool)
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMTableGen" },
        link_flags = {},
        binaries = { "@PREFIX@/bin" },
    },
}
