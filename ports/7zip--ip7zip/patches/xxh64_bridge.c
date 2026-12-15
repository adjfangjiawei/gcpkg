/* Exact 26.06 C/Xxh64.h bridge delegating to external xxHash (ZERO vendored C/Xxh64.c) */
#include "C/Xxh64.h"
#include <xxhash.h>
#include <string.h>

void Xxh64State_Init(CXxh64State *p)
{
  XXH64_state_t *st = XXH64_createState();
  p->gcpkg_xxh_state = st;
  if (st) {
    XXH64_reset(st, 0);
  }
}

void Z7_FASTCALL Xxh64State_UpdateBlocks(CXxh64State *p, const void *data, const void *end)
{
  if (p->gcpkg_xxh_state && data && end && (const Byte *)end > (const Byte *)data) {
    XXH64_update((XXH64_state_t *)p->gcpkg_xxh_state, data, (size_t)((const Byte *)end - (const Byte *)data));
  }
}

UInt64 Xxh64State_Digest(const CXxh64State *p, const void *data, UInt64 totalCount)
{
  if (!p->gcpkg_xxh_state) {
    return 0;
  }
  XXH64_state_t *copy = XXH64_createState();
  if (!copy) {
    return 0;
  }
  XXH64_copyState(copy, (const XXH64_state_t *)p->gcpkg_xxh_state);
  size_t rem = (size_t)(totalCount & (Z7_XXH64_BLOCK_SIZE - 1));
  if (rem > 0 && data) {
    XXH64_update(copy, data, rem);
  }
  UInt64 res = (UInt64)XXH64_digest(copy);
  XXH64_freeState(copy);
  return res;
}

void Xxh64_Init(CXxh64 *p)
{
  p->count = 0;
  Xxh64State_Init(&p->state);
}

void Xxh64_Update(CXxh64 *p, const void *data, size_t size)
{
  if (!data || size == 0) {
    return;
  }
  const Byte *in = (const Byte *)data;
  size_t rem = (size_t)(p->count & (Z7_XXH64_BLOCK_SIZE - 1));
  p->count += (UInt64)size;
  if (rem + size < Z7_XXH64_BLOCK_SIZE) {
    memcpy((Byte *)p->buf64 + rem, in, size);
    return;
  }
  if (rem > 0) {
    size_t fill = Z7_XXH64_BLOCK_SIZE - rem;
    memcpy((Byte *)p->buf64 + rem, in, fill);
    Xxh64State_UpdateBlocks(&p->state, p->buf64, (const Byte *)p->buf64 + Z7_XXH64_BLOCK_SIZE);
    in += fill;
    size -= fill;
  }
  size_t blocks = size & ~(size_t)(Z7_XXH64_BLOCK_SIZE - 1);
  if (blocks > 0) {
    Xxh64State_UpdateBlocks(&p->state, in, in + blocks);
    in += blocks;
    size -= blocks;
  }
  if (size > 0) {
    memcpy(p->buf64, in, size);
  }
}
