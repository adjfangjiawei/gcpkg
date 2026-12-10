#include <Jolt/Jolt.h>
#include <Jolt/RegisterTypes.h>
#include <Jolt/Core/Factory.h>
#include <Jolt/Physics/Collision/Shape/SphereShape.h>
#include <iostream>

int main() {
    JPH::RegisterDefaultAllocator();
    JPH::Factory::sInstance = new JPH::Factory();
    JPH::RegisterTypes();
    JPH::RefConst<JPH::Shape> sphere = new JPH::SphereShape(1.5f);
    JPH::AABox bounds = sphere->GetLocalBounds();
    float vol = sphere->GetVolume();
    sphere = nullptr;
    JPH::UnregisterTypes();
    delete JPH::Factory::sInstance;
    JPH::Factory::sInstance = nullptr;
    if (vol <= 0.0f) return 1;
    std::cout << "JoltPhysics OK: sphere volume=" << vol
              << " max=" << bounds.mMax.GetX() << "\n";
    return 0;
}
