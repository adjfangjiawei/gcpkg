// timescale-timer: Hierarchical Pause & Time-Dilation Timer Core (`ports/curl/splay`).
// Single atomic functional point: pure timing under hierarchical group pause & speed scaling.

#include "timer.hpp"

#include <iostream>
#include <string>

#include <fmt/format.h>
#include <nlohmann/json.hpp>

using json = nlohmann::json;

int main() {
  tstimer::TimeScaleTimer scheduler;
  std::string line;
  while (std::getline(std::cin, line)) {
    if (line.empty()) continue;
    json cmd = json::parse(line);
    const std::string op = cmd.at("op").get<std::string>();

    if (op == "create_group") {
      scheduler.create_group(cmd.at("name").get<std::string>(),
                             cmd.value("parent", std::string("root")),
                             cmd.value("scale", 1.0),
                             cmd.value("paused", false));
    } else if (op == "set_scale") {
      scheduler.set_group_scale(cmd.at("group").get<std::string>(), cmd.at("scale").get<double>());
    } else if (op == "set_paused") {
      scheduler.set_group_paused(cmd.at("group").get<std::string>(), cmd.at("paused").get<bool>());
    } else if (op == "schedule") {
      uint64_t id = scheduler.schedule(cmd.at("spec").get<tstimer::TimerSpec>());
      fmt::print("{}\n", json{{"scheduled", id}, {"next_wakeup_us", scheduler.next_wakeup_wall_us()}}.dump());
    } else if (op == "cancel") {
      fmt::print("{}\n", json{{"cancelled", scheduler.cancel(cmd.at("id").get<uint64_t>())}}.dump());
    } else if (op == "reschedule") {
      fmt::print("{}\n", json{{"rescheduled", scheduler.reschedule(cmd.at("id").get<uint64_t>(),
                                                                   cmd.at("delay_us").get<int64_t>())}}.dump());
    } else if (op == "advance") {
      for (const auto& ev : scheduler.advance_wall_to(cmd.at("to_wall_us").get<int64_t>())) {
        fmt::print("{}\n", json(ev).dump());
      }
    } else if (op == "inspect") {
      auto snap = scheduler.inspect(cmd.at("id").get<uint64_t>());
      fmt::print("{}\n", snap ? json(*snap).dump() : json{{"active", false}}.dump());
    }
  }
  return 0;
}
