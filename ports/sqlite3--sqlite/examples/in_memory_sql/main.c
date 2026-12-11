#include <sqlite3.h>
#include <stdio.h>

int main(void) {
    sqlite3* db = NULL;
    if (sqlite3_open(":memory:", &db) != SQLITE_OK) return 1;
    sqlite3_exec(db, "CREATE TABLE kv(k TEXT, v INT); INSERT INTO kv VALUES('ans', 42);", NULL, NULL, NULL);
    sqlite3_stmt* stmt = NULL;
    sqlite3_prepare_v2(db, "SELECT v FROM kv WHERE k='ans'", -1, &stmt, NULL);
    int val = 0;
    if (sqlite3_step(stmt) == SQLITE_ROW) val = sqlite3_column_int(stmt, 0);
    sqlite3_finalize(stmt);
    sqlite3_close(db);
    printf("sqlite3 version=%s val=%d\n", sqlite3_libversion(), val);
    return val == 42 ? 0 : 1;
}
