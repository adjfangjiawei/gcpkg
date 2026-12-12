#include <cassert>
#include <iostream>
#include <thread>
#include "absl/synchronization/mutex.h"
#include "absl/synchronization/notification.h"
int main() {
  absl::Mutex mu;
  absl::Notification ready;
  int value = 0;
  std::thread t([&] {
    absl::MutexLock l(&mu);
    value = 88;
    ready.Notify();
  });
  ready.WaitForNotification();
  t.join();
  assert(value == 88);
  std::cout << "abseil_synchronization OK value=" << value << "\n";
  return 0;
}
