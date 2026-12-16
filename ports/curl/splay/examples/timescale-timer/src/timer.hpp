#pragma once

#include <cstdint>
#include <functional>
#include <memory>
#include <optional>
#include <string>
#include <unordered_map>
#include <vector>

#include <nlohmann/json.hpp>

#include <curl_atom/splay.h>

namespace tstimer {

using json = nlohmann::json;

enum class RepeatPolicy {
  Once,        // fires a single time
  FixedRate,   // drift-free: next due = previous due + interval (with catchup cap)
  FixedDelay,  // next due = actual fire virtual time + interval
};
NLOHMANN_JSON_SERIALIZE_ENUM(RepeatPolicy, {
    {RepeatPolicy::Once, "once"},
    {RepeatPolicy::FixedRate, "fixed_rate"},
    {RepeatPolicy::FixedDelay, "fixed_delay"},
})

struct TimerSpec {
  std::string group = "root";
  std::string label;
  int64_t delay_us = 0;            // initial delay in the group's virtual microseconds
  int64_t interval_us = 0;         // >0 for repeating timers
  RepeatPolicy repeat = RepeatPolicy::Once;
  int max_fires = 0;               // 0 = unlimited for repeating timers
  int max_catchup_fires = 4;       // cap burst catch-up fires for fixed_rate after large frame steps
};
NLOHMANN_DEFINE_TYPE_NON_INTRUSIVE_WITH_DEFAULT(
    TimerSpec, group, label, delay_us, interval_us, repeat, max_fires, max_catchup_fires)

struct FiredEvent {
  uint64_t timer_id = 0;
  std::string group;
  std::string label;
  int64_t wall_us = 0;
  int64_t virtual_us = 0;
  int fire_count = 0;
  bool completed = false;
};
NLOHMANN_DEFINE_TYPE_NON_INTRUSIVE_WITH_DEFAULT(
    FiredEvent, timer_id, group, label, wall_us, virtual_us, fire_count, completed)

struct TimerSnapshot {
  uint64_t timer_id = 0;
  std::string group;
  std::string label;
  bool active = false;
  bool paused = false;
  int fire_count = 0;
  int64_t remaining_virtual_us = 0;
  std::optional<int64_t> remaining_wall_us;
};
NLOHMANN_DEFINE_TYPE_NON_INTRUSIVE_WITH_DEFAULT(
    TimerSnapshot, timer_id, group, label, active, paused, fire_count, remaining_virtual_us, remaining_wall_us)

// Hierarchical Pause & Time-Dilation Timer Scheduler driven by standalone `ports/curl/splay`.
//
// Each clock group forms a tree under `"root"` with its own pause flag and speed multiplier
// (e.g., 0.25x bullet-time, 2.0x fast-forward, or paused gameplay while UI timers keep running).
// Every running timer holds an intrusive `struct Curl_tree` scheduled at its projected wall-clock
// microsecond deadline; paused groups detach their timers from the splay tree at zero wakeup cost.
class TimeScaleTimer {
 public:
  using Callback = std::function<void(const FiredEvent&)>;

  TimeScaleTimer();
  ~TimeScaleTimer();
  TimeScaleTimer(const TimeScaleTimer&) = delete;
  TimeScaleTimer& operator=(const TimeScaleTimer&) = delete;

  void create_group(const std::string& name,
                    const std::string& parent = "root",
                    double local_scale = 1.0,
                    bool paused = false);
  void set_group_scale(const std::string& name, double local_scale);
  void set_group_paused(const std::string& name, bool paused);

  uint64_t schedule(const TimerSpec& spec, Callback cb = {});
  bool cancel(uint64_t timer_id);
  bool reschedule(uint64_t timer_id, int64_t new_delay_us);

  // Advance wall-clock time to `target_wall_us`, firing all due timers in exact chronological order.
  std::vector<FiredEvent> advance_wall_to(int64_t target_wall_us);

  // O(log N) peek of the earliest wall-clock microsecond when any running timer will fire.
  std::optional<int64_t> next_wakeup_wall_us();

  int64_t now_wall_us() const { return wall_us_; }
  int64_t group_virtual_us(const std::string& group) const;
  double group_effective_scale(const std::string& group) const;
  std::optional<TimerSnapshot> inspect(uint64_t timer_id) const;

 private:
  struct ClockGroup {
    std::string name;
    std::string parent;
    std::vector<std::string> children;
    double local_scale = 1.0;
    bool local_paused = false;
    double effective_scale = 1.0;
    bool effective_paused = false;
    int64_t anchor_wall_us = 0;
    int64_t anchor_virtual_us = 0;
    std::vector<uint64_t> timer_ids;
  };

  struct TimerEntry {
    uint64_t id = 0;
    std::string group;
    std::string label;
    RepeatPolicy policy = RepeatPolicy::Once;
    int64_t interval_us = 0;
    int max_fires = 0;
    int max_catchup_fires = 4;
    int fire_count = 0;
    int64_t due_virtual_us = 0;
    int64_t scheduled_wall_us = 0;
    bool in_splay = false;
    struct Curl_tree splay_node{};
    Callback callback;
  };

  static struct curltime us_to_curltime(int64_t us);
  static int64_t curltime_to_us(struct curltime t);

  int64_t current_virtual_us(const ClockGroup& g, int64_t at_wall_us) const;
  std::optional<int64_t> project_to_wall_us(const ClockGroup& g, int64_t target_virtual_us) const;

  void attach_splay(TimerEntry& entry, int64_t wall_deadline_us);
  void detach_splay(TimerEntry& entry);
  void sync_group_subtree(const std::string& group_name);
  void reproject_group_timers(ClockGroup& g);

  int64_t wall_us_ = 0;
  uint64_t next_timer_id_ = 1;
  struct Curl_tree* splay_root_ = nullptr;
  std::unordered_map<std::string, ClockGroup> groups_;
  std::unordered_map<uint64_t, std::unique_ptr<TimerEntry>> timers_;
};

}  // namespace tstimer
