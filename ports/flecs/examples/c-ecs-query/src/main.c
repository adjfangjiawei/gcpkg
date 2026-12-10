#include <flecs.h>
#include <stdio.h>

typedef struct { double x, y; } Position;
typedef struct { double x, y; } Velocity;

int main(void) {
    ecs_world_t *world = ecs_init();
    ECS_COMPONENT(world, Position);
    ECS_COMPONENT(world, Velocity);

    ecs_entity_t e = ecs_new(world);
    ecs_set(world, e, Position, {10.0, 20.0});
    ecs_set(world, e, Velocity, {1.0, 2.0});

    const Position *p = ecs_get(world, e, Position);
    const Velocity *v = ecs_get(world, e, Velocity);
    if (!p || !v || p->x + v->x != 11.0) { ecs_fini(world); return 1; }
    printf("flecs C ECS OK: pos=(%.1f, %.1f)\n", p->x + v->x, p->y + v->y);
    ecs_fini(world);
    return 0;
}
