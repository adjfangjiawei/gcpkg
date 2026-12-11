#include <glog/logging.h>
#include <iostream>

int main(int argc, char* argv[]) {
    FLAGS_logtostderr = 1;
    google::InitGoogleLogging(argv[0]);
    LOG(INFO) << "glog initialized cleanly";
    google::ShutdownGoogleLogging();
    std::cout << "glog ok\n";
    return 0;
}
