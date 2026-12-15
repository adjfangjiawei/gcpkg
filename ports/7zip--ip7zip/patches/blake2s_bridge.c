/* Exact 26.06 C/Blake2.h bridge delegating to external libb2 (ZERO vendored C/Blake2s.c) */
#include "C/Blake2.h"
#include <blake2.h>
#include <stdlib.h>
#include <string.h>

BoolInt Blake2sp_SetFunction(CBlake2sp *p, unsigned algo)
{
  (void)p;
  (void)algo;
  return 1;
}

void z7_Black2sp_Prepare(void) {}

void Blake2sp_Init(CBlake2sp *p)
{
  blake2sp_state *st = (blake2sp_state *)malloc(sizeof(blake2sp_state));
  p->gcpkg_b2_ctx = st;
  if (st) {
    blake2sp_init(st, Z7_BLAKE2S_DIGEST_SIZE);
  }
}

void Blake2sp_InitState(CBlake2sp *p)
{
  if (!p->gcpkg_b2_ctx) {
    Blake2sp_Init(p);
    return;
  }
  blake2sp_init((blake2sp_state *)p->gcpkg_b2_ctx, Z7_BLAKE2S_DIGEST_SIZE);
}

void Blake2sp_Update(CBlake2sp *p, const Byte *data, size_t size)
{
  if (p->gcpkg_b2_ctx && data && size > 0) {
    blake2sp_update((blake2sp_state *)p->gcpkg_b2_ctx, data, size);
  }
}

void Blake2sp_Final(CBlake2sp *p, Byte *digest)
{
  if (p->gcpkg_b2_ctx) {
    blake2sp_final((blake2sp_state *)p->gcpkg_b2_ctx, digest, Z7_BLAKE2S_DIGEST_SIZE);
    free(p->gcpkg_b2_ctx);
    p->gcpkg_b2_ctx = NULL;
  } else {
    memset(digest, 0, Z7_BLAKE2S_DIGEST_SIZE);
  }
}
