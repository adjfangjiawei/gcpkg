#include <hiredis/hiredis.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    char *cmd = NULL;
    int len = redisFormatCommand(&cmd, "SET %s %d", "counter", 42);
    if (len <= 0 || !cmd) return 1;

    redisReader *r = redisReaderCreate();
    const char *resp = "*2\r\n$5\r\nhello\r\n:42\r\n";
    redisReaderFeed(r, resp, strlen(resp));
    void *reply_ptr = NULL;
    if (redisReaderGetReply(r, &reply_ptr) != REDIS_OK || !reply_ptr) return 2;
    redisReply *rep = (redisReply *)reply_ptr;
    int ok = (rep->type == REDIS_REPLY_ARRAY && rep->elements == 2 &&
              strcmp(rep->element[0]->str, "hello") == 0 && rep->element[1]->integer == 42);
    freeReplyObject(rep);
    redisReaderFree(r);
    redisFreeCommand(cmd);
    if (!ok) return 3;
    printf("hiredis RESP format+parse OK: cmd_len=%d\n", len);
    return 0;
}
