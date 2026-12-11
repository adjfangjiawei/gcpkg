#include <BulletInverseDynamics/MultiBodyTree.hpp>
#include <iostream>

int main() {
    btInverseDynamics::MultiBodyTree tree;
    tree.setAcceptInvalidMassParameters(true);
    std::cout << "bullet-inversedynamics accept_invalid=" << tree.getAcceptInvalidMassProperties() << "\n";
    return tree.getAcceptInvalidMassProperties() ? 0 : 1;
}
