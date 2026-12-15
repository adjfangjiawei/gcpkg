#include "timer.hpp"

#include <algorithm>
#include <cmath>
#include <ranges>
#include <stdexcept>

#include <fmt/format.h>

namespace tstimer {

namespace {
constexpr double kMinActiveScale = 1e-9;
}  // namespace

TimeScaleTimer::TimeScaleTimer() {
  ClockGroup root;
  root.name = "root";
  groups_.emplace("root", std::move(root));
}

TimeScaleTimer::~TimeScaleTimer() {
  for (auto& [_, entry] : timers_) detach_splay(*entry);
}

struct curltime TimeScaleTimer::us_to_curltime(int64_t us) {
  int64_t clamped = std::max<int64_t>(0, us);
  struct curltime ct{};
  ct.tv_sec = static_cast<time_t>(clamped / 1000000);
  ct.tv_usec = static_cast<int>(clamped % 1000000);
  return ct;
}

int64_t TimeScaleTimer::curltime_to_us(struct curltime t) {
  return static_cast<int64_t>(t.tv_sec) * 1000000 + static_cast<int64_t>(t.tv_usec);
}

RepeatPolicy TimeScaleTimer::parse_repeat_policy(const std::string& s) {
  if (s == "fixed_rate") return RepeatPolicy::FixedRate;
  if (s == "fixed_delay") return RepeatPolicy::FixedDelay;
  return RepeatPolicy::Once;
}

int64_t TimeScaleTimer::current_virtual_us(const ClockGroup& g, int64_t at_wall_us) const {
  if (g.effective_paused || g.effective_scale <= kMinActiveScale) {
    return g.anchor_virtual_us;
  }
  int64_t delta_wall = std::max<int64_t>(0, at_wall_us - g.anchor_wall_us);
  int64_t delta_virt = static_cast<int64_t>(std::llround(static_cast<double>(delta_wall) * g.effective_scale));
  return g.anchor_virtual_us + delta_virt;
}

std::optional<int64_t> TimeScaleTimer::project_to_wall_us(const ClockGroup& g, int64_t target_virtual_us) const {
  if (g.effective_paused || g.effective_scale <= kMinActiveScale) {
    return std::nullopt;
  }
  int64_t rem_virt = target_virtual_us - g.anchor_virtual_us;
  if (rem_virt <= 0) return wall_us_;
  int64_t rem_wall = static_cast<int64_t>(std::ceil(static_cast<double>(rem_virt) / g.effective_scale));
  return std::max(wall_us_, g.anchor_wall_us + rem_wall);
}

void TimeScaleTimer::attach_splay(TimerEntry& entry, int64_t wall_deadline_us) {
  detach_splay(entry);
  entry.scheduled_wall_us = wall_deadline_us;
  Curl_splayset(&entry.splay_node, &entry);
  splay_root_ = Curl_splayinsert(us_to_curltime(wall_deadline_us), splay_root_, &entry.splay_node);
  entry.in_splay = true;
}

void TimeScaleTimer::detach_splay(TimerEntry& entry) {
  if (!entry.in_splay) return;
  struct Curl_tree* new_root = nullptr;
  if (Curl_splayremove(splay_root_, &entry.splay_node, &new_root) == 0) {
    splay_root_ = new_root;
  }
  entry.in_splay = false;
}

void TimeScaleTimer::reproject_group_timers(ClockGroup& g) {
  for (uint64_t tid : g.timer_ids) {
    auto it = timers_.find(tid);
    if (it == timers_.end()) continue;
    TimerEntry& entry = *it->second;
    if (auto wall_due = project_to_wall_us(g, entry.due_virtual_us)) {
      attach_splay(entry, *wall_due);
    } else {
      detach_splay(entry);
    }
  }
}

void TimeScaleTimer::sync_group_subtree(const std::string& group_name) {
  ClockGroup& g = groups_.at(group_name);
  // Materialize virtual clock up to current `wall_us_` BEFORE changing speed/pause state
  g.anchor_virtual_us = current_virtual_us(g, wall_us_);
  g.anchor_wall_us = wall_us_;

  if (g.parent.empty()) {
    g.effective_scale = g.local_scale;
    g.effective_paused = g.local_paused || (g.local_scale <= kMinActiveScale);
  } else {
    const ClockGroup& p = groups_.at(g.parent);
    g.effective_scale = p.effective_scale * g.local_scale;
    g.effective_paused = p.effective_paused || g.local_paused || (g.effective_scale <= kMinActiveScale);
  }

  reproject_group_timers(g);
  for (const auto& child : g.children) {
    sync_group_subtree(child);
  }
}

void TimeScaleTimer::create_group(const std::string& name,
                                  const std::string& parent,
                                  double local_scale,
                                  bool paused) {
  if (name.empty() || groups_.contains(name)) {
    throw std::invalid_argument(fmt::format("Invalid or duplicate clock group '{}'", name));
  }
  if (!groups_.contains(parent)) {
    throw std::invalid_argument(fmt::format("Parent clock group '{}' does not exist", parent));
  }
  if (local_scale < 0.0 || !std::isfinite(local_scale)) {
    throw std::invalid_argument(fmt::format("Clock group '{}' scale must be finite and >= 0", name));
  }

  ClockGroup g;
  g.name = name;
  g.parent = parent;
  g.local_scale = local_scale;
  g.local_paused = paused;
  g.anchor_wall_us = wall_us_;
  g.anchor_virtual_us = 0;

  groups_.at(parent).children.push_back(name);
  groups_.emplace(name, std::move(g));
  sync_group_subtree(name);
}

void TimeScaleTimer::set_group_scale(const std::string& name, double local_scale) {
  auto it = groups_.find(name);
  if (it == groups_.end()) throw std::invalid_argument(fmt::format("Unknown clock group '{}'", name));
  if (local_scale < 0.0 || !std::isfinite(local_scale)) {
    throw std::invalid_argument("time scale must be finite and >= 0");
  }
  it->second.local_scale = local_scale;
  sync_group_subtree(name);
}

void TimeScaleTimer::set_group_paused(const std::string& name, bool paused) {
  auto it = groups_.find(name);
  if (it == groups_.end()) throw std::invalid_argument(fmt::format("Unknown clock group '{}'", name));
  it->second.local_paused = paused;
  sync_group_subtree(name);
}

uint64_t TimeScaleTimer::schedule(const TimerSpec& spec, Callback cb) {
  auto git = groups_.find(spec.group);
  if (git == groups_.end()) {
    throw std::invalid_argument(fmt::format("Unknown clock group '{}'", spec.group));
  }
  ClockGroup& g = git->second;
  const RepeatPolicy pol = parse_repeat_policy(spec.repeat);
  if (pol != RepeatPolicy::Once && spec.interval_us <= 0) {
    throw std::invalid_argument("Repeating timer requires interval_us > 0");
  }

  auto entry = std::make_unique<TimerEntry>();
  entry->id = next_timer_id_++;
  entry->group = spec.group;
  entry->label = spec.label;
  entry->policy = pol;
  entry->interval_us = spec.interval_us;
  entry->max_fires = spec.max_fires;
  entry->max_catchup_fires = std::max(1, spec.max_catchup_fires);
  entry->callback = std::move(cb);

  const int64_t now_virt = current_virtual_us(g, wall_us_);
  const int64_t initial_delay = std::max<int64_t>(0, spec.delay_us > 0 ? spec.delay_us : spec.interval_us);
  entry->due_virtual_us = now_virt + initial_delay;

  uint64_t id = entry->id;
  TimerEntry* raw = entry.get();
  timers_.emplace(id, std::move(entry));
  g.timer_ids.push_back(id);

  if (auto wall_due = project_to_wall_us(g, raw->due_virtual_us)) {
    attach_splay(*raw, *wall_due);
  }
  return id;
}

bool TimeScaleTimer::cancel(uint64_t timer_id) {
  auto it = timers_.find(timer_id);
  if (it == timers_.end()) return false;
  detach_splay(*it->second);
  if (auto git = groups_.find(it->second->group); git != groups_.end()) {
    std::erase(git->second.timer_ids, timer_id);
  }
  timers_.erase(it);
  return true;
}

bool TimeScaleTimer::reschedule(uint64_t timer_id, int64_t new_delay_us) {
  auto it = timers_.find(timer_id);
  if (it == timers_.end()) return false;
  TimerEntry& entry = *it->second;
  ClockGroup& g = groups_.at(entry.group);
  entry.due_virtual_us = current_virtual_us(g, wall_us_) + std::max<int64_t>(0, new_delay_us);
  if (auto wall_due = project_to_wall_us(g, entry.due_virtual_us)) {
    attach_splay(entry, *wall_due);
  } else {
    detach_splay(entry);
  }
  return true;
}

std::vector<FiredEvent> TimeScaleTimer::advance_wall_to(int64_t target_wall_us) {
  std::vector<FiredEvent> fired;
  if (target_wall_us < wall_us_) return fired;

  while (splay_root_ != nullptr) {
    struct Curl_tree* due_node = nullptr;
    splay_root_ = Curl_splaygetbest(us_to_curltime(target_wall_us), splay_root_, &due_node);
    if (!due_node) break;

    auto* first = static_cast<TimerEntry*>(Curl_splayget(due_node));
    first->in_splay = false;
    const int64_t batch_wall = first->scheduled_wall_us;

    // Drain all timers tied at the exact same wall microsecond so firing order is deterministic by timer ID
    std::vector<uint64_t> batch_ids = {first->id};
    while (splay_root_ != nullptr) {
      struct Curl_tree* same = nullptr;
      splay_root_ = Curl_splaygetbest(us_to_curltime(batch_wall), splay_root_, &same);
      if (!same) break;
      auto* e = static_cast<TimerEntry*>(Curl_splayget(same));
      e->in_splay = false;
      batch_ids.push_back(e->id);
    }
    std::ranges::sort(batch_ids);

    wall_us_ = batch_wall;
    for (uint64_t tid : batch_ids) {
      auto it = timers_.find(tid);
      if (it == timers_.end()) continue;
      TimerEntry& entry = *it->second;
      ClockGroup& g = groups_.at(entry.group);
      const int64_t virt_now = current_virtual_us(g, wall_us_);

      entry.fire_count++;
      bool done = (entry.policy == RepeatPolicy::Once) ||
                  (entry.max_fires > 0 && entry.fire_count >= entry.max_fires);

      FiredEvent ev{entry.id, entry.group, entry.label, wall_us_, virt_now, entry.fire_count, done};
      Callback cb_copy = entry.callback;

      if (done) {
        std::erase(g.timer_ids, tid);
        timers_.erase(it);
      } else {
        if (entry.policy == RepeatPolicy::FixedRate) {
          entry.due_virtual_us += entry.interval_us;
          // Prevent spiral-of-death bursts after long stalls by capping missed catch-up intervals
          int64_t min_allowed = virt_now - entry.interval_us * entry.max_catchup_fires;
          if (entry.due_virtual_us < min_allowed) {
            int64_t skipped = (min_allowed - entry.due_virtual_us + entry.interval_us - 1) / entry.interval_us;
            entry.due_virtual_us += skipped * entry.interval_us;
          }
        } else {
          entry.due_virtual_us = virt_now + entry.interval_us;
        }
        if (auto next_wall = project_to_wall_us(g, entry.due_virtual_us)) {
          attach_splay(entry, *next_wall);
        }
      }

      if (cb_copy) cb_copy(ev);
      fired.push_back(std::move(ev));
    }
  }

  wall_us_ = target_wall_us;
  return fired;
}

std::optional<int64_t> TimeScaleTimer::next_wakeup_wall_us() {
  if (!splay_root_) return std::nullopt;
  splay_root_ = Curl_splay(us_to_curltime(0), splay_root_);
  return curltime_to_us(splay_root_->key);
}

int64_t TimeScaleTimer::group_virtual_us(const std::string& group) const {
  return current_virtual_us(groups_.at(group), wall_us_);
}

double TimeScaleTimer::group_effective_scale(const std::string& group) const {
  const ClockGroup& g = groups_.at(group);
  return g.effective_paused ? 0.0 : g.effective_scale;
}

std::optional<TimerSnapshot> TimeScaleTimer::inspect(uint64_t timer_id) const {
  auto it = timers_.find(timer_id);
  if (it == timers_.end()) return std::nullopt;
  const TimerEntry& entry = *it->second;
  const ClockGroup& g = groups_.at(entry.group);
  int64_t rem_virt = std::max<int64_t>(0, entry.due_virtual_us - current_virtual_us(g, wall_us_));

  TimerSnapshot snap;
  snap.timer_id = entry.id;
  snap.group = entry.group;
  snap.label = entry.label;
  snap.active = true;
  snap.paused = g.effective_paused;
  snap.fire_count = entry.fire_count;
  snap.remaining_virtual_us = rem_virt;
  if (auto w = project_to_wall_us(g, entry.due_virtual_us)) {
    snap.remaining_wall_us = std::max<int64_t>(0, *w - wall_us_);
  }
  return snap;
}

}  // namespace tstimer
