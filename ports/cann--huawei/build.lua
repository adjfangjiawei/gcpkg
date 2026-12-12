-- cann 9.0.0 -- gcpkg port definition.
-- The .run installers are ~1-2 GB and licence-gated; point GCPKG_CANN_HOME (or ASCEND_HOME_PATH) at an installed toolkit.


local external = require("gcpkg.build.external")

return external.declare {
    sdk = {
        env = "GCPKG_CANN_HOME",
        default = "/usr/local/Ascend/ascend-toolkit/latest",
        url = "https://www.hiascend.com/developer/download/community/",
        description = "Huawei CANN Ascend toolkit (AscendCL / ops)",
        alt_env = {
            "ASCEND_HOME_PATH",
            "ASCEND_HOME",
          },
        probe = {
            "include/acl/acl.h",
          },
        includes = {
            "include",
          },
        libdirs = {
            "lib64",
          },
        binaries = {
            "bin",
          },
        libs = {
            "ascendcl",
          },
    },
}
