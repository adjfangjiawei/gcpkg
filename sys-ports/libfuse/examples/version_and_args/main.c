#include <fuse.h>
#include <fuse_opt.h>
#include <stdio.h>

int main(void) {
    struct fuse_args args = FUSE_ARGS_INIT(0, NULL);
    fuse_opt_add_arg(&args, "myfs");
    fuse_opt_add_arg(&args, "-f");
    printf("fuse version=%d (%s) argc=%d\n", fuse_version(), fuse_pkgversion(), args.argc);
    int ok = (fuse_version() >= 30 && args.argc == 2);
    fuse_opt_free_args(&args);
    return ok ? 0 : 1;
}
