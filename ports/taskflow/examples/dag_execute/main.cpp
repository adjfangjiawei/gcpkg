#include <taskflow/taskflow.hpp>
#include <cstdio>

int main() {
    tf::Executor executor(2);
    tf::Taskflow tf;
    int val = 0;
    auto a = tf.emplace([&]() { val += 10; });
    auto b = tf.emplace([&]() { val *= 4; });
    a.precede(b);
    executor.run(tf).wait();
    std::printf("taskflow val=%d\n", val);
    return val == 40 ? 0 : 1;
}
