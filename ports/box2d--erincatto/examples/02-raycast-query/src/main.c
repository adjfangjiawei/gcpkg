#include <assert.h>
#include <box2d/box2d.h>
#include <stdio.h>

int main(void) {
    b2WorldDef wdef = b2DefaultWorldDef();
    b2WorldId world = b2CreateWorld(&wdef);
    b2BodyDef bdef = b2DefaultBodyDef();
    bdef.position = (b2Vec2){5.0f, 0.0f};
    b2BodyId wall = b2CreateBody(world, &bdef);
    b2Polygon box = b2MakeBox(1.0f, 5.0f);
    b2ShapeDef sdef = b2DefaultShapeDef();
    b2CreatePolygonShape(wall, &sdef, &box);

    b2RayResult hit = b2World_CastRayClosest(world, (b2Vec2){0.0f, 0.0f}, (b2Vec2){10.0f, 0.0f}, b2DefaultQueryFilter());
    assert(hit.hit && hit.point.x > 3.9f && hit.point.x < 4.1f);
    printf("Box2D raycast hit at x=%.2f\n", hit.point.x);
    b2DestroyWorld(world);
    return 0;
}
