#include <duckdb.h>
#include <stdio.h>

int main(void) {
    duckdb_database db;
    duckdb_connection con;
    if (duckdb_open(NULL, &db) == DuckDBError) return 1;
    if (duckdb_connect(db, &con) == DuckDBError) return 2;

    duckdb_result res;
    if (duckdb_query(con, "CREATE TABLE t(x INT); INSERT INTO t VALUES (10),(20),(30);", NULL) == DuckDBError) return 3;
    if (duckdb_query(con, "SELECT SUM(x), COUNT(*) FROM t;", &res) == DuckDBError) return 4;

    int64_t sum = duckdb_value_int64(&res, 0, 0);
    int64_t cnt = duckdb_value_int64(&res, 1, 0);
    duckdb_destroy_result(&res);
    duckdb_disconnect(&con);
    duckdb_close(&db);

    if (sum != 60 || cnt != 3) return 5;
    printf("duckdb C API OK: sum=%lld count=%lld\n", (long long)sum, (long long)cnt);
    return 0;
}
