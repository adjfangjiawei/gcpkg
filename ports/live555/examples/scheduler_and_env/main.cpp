#include <BasicUsageEnvironment.hh>
#include <liveMedia_version.hh>
#include <cstdio>

int main() {
    TaskScheduler *sched = BasicTaskScheduler::createNew();
    UsageEnvironment *env = BasicUsageEnvironment::createNew(*sched);
    std::printf("live555 %s env=%p\n", LIVEMEDIA_LIBRARY_VERSION_STRING, (void *)env);
    env->reclaim();
    delete sched;
    return 0;
}
