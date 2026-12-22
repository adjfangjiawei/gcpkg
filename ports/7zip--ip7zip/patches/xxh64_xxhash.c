/* The functions of 7-Zip's C/Xxh64.h on top of xxHash, which takes the place of C/Xxh64.c. */
#define XXH_STATIC_LINKING_ONLY /* for the size of XXH64_state_t */
#include <xxhash.h>
#include <string.h>
#include "C/Xxh64.h"

/* patches/Xxh64_h.yaml makes CXxh64State large enough to hold the state of xxHash */
typedef char state_fits_into_CXxh64State[sizeof(XXH64_state_t) <= sizeof(CXxh64State) ? 1 : -1];

#define STATE(p) ((XXH64_state_t *)(void *)(p))

void Xxh64State_Init(CXxh64State *p)
{
  XXH64_reset(STATE(p), 0);
}

/* The blocks are whole, so nothing remains in the buffer that xxHash keeps for incomplete ones. */
void Z7_FASTCALL Xxh64State_UpdateBlocks(CXxh64State *p, const void *data, const void *end)
{
  XXH64_update(STATE(p), data, (size_t)((const Byte *)end - (const Byte *)data));
}

UInt64 Xxh64State_Digest(const CXxh64State *p, const void *data, UInt64 totalCount)
{
  XXH64_state_t copy;
  memcpy(&copy, p, sizeof(copy));
  XXH64_update(&copy, data, (size_t)(totalCount & (Z7_XXH64_BLOCK_SIZE - 1)));
  return XXH64_digest(&copy);
}

void Xxh64_Init(CXxh64 *p)
{
  Xxh64State_Init(&p->state);
  p->count = 0;
}

void Xxh64_Update(CXxh64 *p, const void *_data, size_t size)
{
  const Byte *data = (const Byte *)_data;
  const size_t pos = (size_t)p->count & (Z7_XXH64_BLOCK_SIZE - 1);
  Byte *buf = (Byte *)p->buf64;
  size_t blocks;
  if (size == 0)
    return;
  p->count += size;
  if (pos != 0)
  {
    const size_t rem = Z7_XXH64_BLOCK_SIZE - pos;
    if (size < rem)
    {
      memcpy(buf + pos, data, size);
      return;
    }
    memcpy(buf + pos, data, rem);
    Xxh64State_UpdateBlocks(&p->state, buf, buf + Z7_XXH64_BLOCK_SIZE);
    data += rem;
    size -= rem;
  }
  blocks = size & ~(size_t)(Z7_XXH64_BLOCK_SIZE - 1);
  if (blocks != 0)
    Xxh64State_UpdateBlocks(&p->state, data, data + blocks);
  memcpy(buf, data + blocks, size - blocks);
}
