#include <msdfgen.h>
#include <cstdio>

int main() {
    msdfgen::Shape shape;
    msdfgen::Contour &c = shape.addContour();
    c.addEdge(msdfgen::EdgeHolder(msdfgen::Point2(0, 0), msdfgen::Point2(4, 0)));
    c.addEdge(msdfgen::EdgeHolder(msdfgen::Point2(4, 0), msdfgen::Point2(4, 4)));
    c.addEdge(msdfgen::EdgeHolder(msdfgen::Point2(4, 4), msdfgen::Point2(0, 4)));
    c.addEdge(msdfgen::EdgeHolder(msdfgen::Point2(0, 4), msdfgen::Point2(0, 0)));
    shape.normalize();
    msdfgen::Bitmap<float, 1> bmp(16, 16);
    msdfgen::generateSDF(bmp, shape, msdfgen::Projection(msdfgen::Vector2(4, 4), msdfgen::Vector2(0, 0)), 2.0);
    std::printf("msdfgen-core center=%.3f\n", bmp(8, 8)[0]);
    return bmp(8, 8)[0] > 0.5f ? 0 : 1;
}
