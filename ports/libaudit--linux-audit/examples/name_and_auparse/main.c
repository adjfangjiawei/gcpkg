#include <libaudit.h>
#include <auparse.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    int msg = audit_name_to_msg_type("USER_LOGIN");
    const char *mname = audit_msg_type_to_name(msg);
    const char *rec = "type=USER_LOGIN msg=audit(1700000000.000:1): pid=100 uid=0 res=success\n";
    auparse_state_t *au = auparse_init(AUSOURCE_BUFFER, rec);
    if (!au) return 1;
    int got = auparse_first_record(au);
    const char *pid = auparse_find_field(au, "pid") ? auparse_get_field_str(au) : NULL;
    printf("msg=%s(%d) got=%d pid=%s\n", mname ? mname : "?", msg, got, pid ? pid : "?");
    auparse_destroy(au);
    return (msg > 0 && pid && strcmp(pid, "100") == 0) ? 0 : 2;
}
