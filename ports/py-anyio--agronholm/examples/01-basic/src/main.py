#!/usr/bin/env python3
"""Real Python example for anyio: structured concurrency with task groups & memory streams."""
import anyio


async def run_pipeline() -> list[int]:
    send_stream, recv_stream = anyio.create_memory_object_stream[int](max_buffer_size=8)
    results: list[int] = []

    async def producer() -> None:
        async with send_stream:
            for x in (1, 2, 3, 4):
                await send_stream.send(x * 10)

    async def consumer() -> None:
        async with recv_stream:
            async for item in recv_stream:
                results.append(item)

    async with anyio.create_task_group() as tg:
        tg.start_soon(producer)
        tg.start_soon(consumer)
    return results


def main() -> None:
    out = anyio.run(run_pipeline)
    assert out == [10, 20, 30, 40], out
    print(f"anyio task_group + memory_object_stream OK: {out}")


if __name__ == "__main__":
    main()
