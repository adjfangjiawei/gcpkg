#include <lmdb.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>

int main(void) {
    const char *dir = "/tmp/gcpkg_lmdb_ex";
    mkdir(dir, 0755);
    MDB_env *env = NULL;
    if (mdb_env_create(&env) != 0) return 1;
    if (mdb_env_open(env, dir, 0, 0664) != 0) return 2;
    MDB_txn *txn = NULL;
    MDB_dbi dbi;
    mdb_txn_begin(env, NULL, 0, &txn);
    mdb_dbi_open(txn, NULL, 0, &dbi);
    MDB_val k = { 3, (void *)"key" }, v = { 5, (void *)"gcpkg" }, out = {0};
    mdb_put(txn, dbi, &k, &v, 0);
    int rc = mdb_get(txn, dbi, &k, &out);
    int ok = (rc == 0 && out.mv_size == 5 && memcmp(out.mv_data, "gcpkg", 5) == 0);
    printf("lmdb %s val=%.*s\n", mdb_version(NULL, NULL, NULL), (int)out.mv_size, (char *)out.mv_data);
    mdb_txn_abort(txn);
    mdb_env_close(env);
    return ok ? 0 : 3;
}
