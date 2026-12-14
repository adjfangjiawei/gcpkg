local common = load_local("../_common.lua")
return common.atom {
    atom_name = "kex",
    lib_name = "ssh2_kex",
    cmake_package = "libssh2_kex",
    cmake_target = "libssh2::kex",
    pc_name = "libssh2_kex",
    description = "libssh2 atomic SSH2 key exchange component",
}
