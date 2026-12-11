#include <uthash.h>
#include <stdio.h>
#include <stdlib.h>

struct Item {
    int id;
    int val;
    UT_hash_handle hh;
};

int main(void) {
    struct Item* map = NULL;
    struct Item a = {1, 42, {0}};
    HASH_ADD_INT(map, id, &a);
    int key = 1;
    struct Item* found = NULL;
    HASH_FIND_INT(map, &key, found);
    printf("uthash found=%d val=%d\n", found != NULL ? 1 : 0, found ? found->val : -1);
    HASH_DEL(map, &a);
    return (found && found->val == 42) ? 0 : 1;
}
