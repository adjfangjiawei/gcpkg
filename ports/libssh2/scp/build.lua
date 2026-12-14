local common = load_local("../_common.lua")
return common.atom {
    atom_name = "scp",
    lib_name = "ssh2_scp",
    cmake_package = "libssh2_scp",
    cmake_target = "libssh2::scp",
    pc_name = "libssh2_scp",
    description = "libssh2 atomic SCP subsystem component",
}
