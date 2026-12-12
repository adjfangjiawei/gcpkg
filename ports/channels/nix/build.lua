-- channels/nix -- versioned microkernel install-channel port.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))

return common.channel_port {
    name = "nix",
    version = "1.0.0",
    homepage = "https://nixos.org/",
    description = "Nix package manager install channel plugin",
}
