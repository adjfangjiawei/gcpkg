#include <nanoflann.hpp>
#include <cstdio>
#include <vector>

struct Cloud {
    struct Pt { float x, y; };
    std::vector<Pt> pts;
    inline size_t kdtree_get_point_count() const { return pts.size(); }
    inline float kdtree_get_pt(size_t idx, size_t dim) const { return dim == 0 ? pts[idx].x : pts[idx].y; }
    template <class BBOX> bool kdtree_get_bbox(BBOX &) const { return false; }
};

int main() {
    Cloud c{{{0,0}, {5,5}, {10,10}}};
    using KD = nanoflann::KDTreeSingleIndexAdaptor<nanoflann::L2_Simple_Adaptor<float, Cloud>, Cloud, 2>;
    KD idx(2, c);
    idx.buildIndex();
    float q[2] = {4.8f, 5.1f};
    uint32_t ret_idx = 0;
    float out_dist = 0;
    idx.knnSearch(q, 1, &ret_idx, &out_dist);
    std::printf("nanoflann nearest idx=%u dist2=%.3f\n", ret_idx, out_dist);
    return ret_idx == 1 ? 0 : 1;
}
