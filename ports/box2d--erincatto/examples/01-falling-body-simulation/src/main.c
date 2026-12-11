#include <assert.h>
#include <box2d/box2d.h>
#include <stdio.h>

int main(void) {
    b2WorldDef wdef = b2DefaultWorldDef();
    wdef.gravity = (b2Vec2){0.0f, -10.0f};
    b2WorldId world = b2CreateWorld(&wdef);

    b2BodyDef gdef = b2DefaultBodyDef();
    gdef.position = (b2Vec2){0.0f, -10.0f};
    b2BodyId ground = b2CreateBody(world, &gdef);
    b2Polygon gbox = b2MakeBox(50.0f, 10.0f);
    b2ShapeDef gsdef = b2DefaultShapeDef();
    b2CreatePolygonShape(ground, &gsdef, &gbox);

    b2BodyDef bdef = b2DefaultBodyDef();
    bdef.type = b2_dynamicBody;
    bdef.position = (b2Vec2){0.0f, 4.0f};
    b2BodyId body = b2CreateBody(world, &bdef);
    b2Polygon box = b2MakeBox(1.0f, 1.0f);
    b2ShapeDef sdef = b2DefaultShapeDef();
    sdef.density = 1.0f;
    b2CreatePolygonShape(body, &sdef, &box);

    for (int i = 0; i < 60; ++i) b2World_Step(world, 1.0f / 60.0f, 4);
    b2Vec2 pos = b2Body_GetPosition(body);
    assert(pos.y < 3.5f);
    printf("Box2D 3.x body landed at y=%.2f\n", pos.y);
    b2DestroyWorld(world);
    return 0;
}
