local common = load_local("../_common.lua")
return common.atom {
    atom_name = "hostkey",
    lib_name = "ssh2_hostkey",
    cmake_package = "libssh2_hostkey",
    cmake_target = "libssh2::hostkey",
    pc_name = "libssh2_hostkey",
    description = "libssh2 atomic hostkey, known_hosts, and publickey component",
}
