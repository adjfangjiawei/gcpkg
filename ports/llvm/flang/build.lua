-- llvm/flang 19.1.7 -- LLVM Flang Fortran 2018/2023 compiler (Clang/LLD native).
local external = require("gcpkg.build.external")
local toolchain = require("gcpkg.toolchain")

return external.declare {
    name = "llvm/flang",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://flang.llvm.org",
    description = "LLVM Flang modern Fortran compiler frontend (Clang/LLD native)",
    abi_surface = "tool",
    dependencies = { "llvm" },
    sdk = {
        env = "GCPKG_FLANG_HOME",
        alt_env = { "GCPKG_LLVM_HOME", "LLVM_HOME" },
        default = function()
            local roots = toolchain.llvm_roots()
            return roots[1] or "/usr"
        end,
        url = "https://apt.llvm.org",
        description = "LLVM Flang Fortran compiler (install via apt install flang-23 or set GCPKG_FLANG_HOME)",
        probe = { "bin/flang" },
        includes = { "include" },
        libdirs = { "lib" },
        binaries = { "bin" },
        libs = { "FortranRuntime", "FortranDecimal" },
    },
}
