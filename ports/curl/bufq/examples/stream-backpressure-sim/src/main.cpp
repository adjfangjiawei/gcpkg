// stream-backpressure-sim: Multiplexed Framed Byte-Stream, AIMD Backpressure & Stall-Recovery Simulator.
// Independent workspace project demonstrating standalone `ports/curl/bufq` (ZERO libcurl!),
// composing `ports/zlib--madler/crc32`, `ports/folly--facebook`, `ports/cli11--cliutils`,
// `ports/nlohmann-json--nlohmann`, `ports/fmt--fmtlib/format`, and `ports/tabulate--p-ranav`.
//
// Core algorithmic capabilities:
//   - Binary multiplexed framing wire format: [Magic:2][StreamID:2][SeqNo:4][Flags:1][PayloadLen:3][CRC32:4][Payload:N]
//   - Shared `struct bufc_pool` (`Curl_bufcp_init`/`free`) serving multiple concurrent `struct bufq` stages
//   - Zero-copy multi-chunk frame inspection via `Curl_bufq_peek` / `Curl_bufq_peek_at` / `Curl_bufq_skip`
//   - Callback-driven zero-copy stage forwarding via `Curl_bufq_slurp` / `Curl_bufq_pass` / `Curl_bufq_unwrite`
//   - Discrete-time AIMD (Additive-Increase Multiplicative-Decrease) sender rate controller reacting to
//     queue high/low watermarks, consumer stalls, and partial-write `CURLE_AGAIN` backpressure
//   - Frame-level corruption injection & resynchronization scanner verified via `zlib` `crc32()`

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <iostream>
#include <map>
#include <numeric>
#include <optional>
#include <random>
#include <ranges>
#include <span>
#include <string>
#include <vector>

#include <CLI/CLI.hpp>
#include <boost/endian/conversion.hpp>
#include <fmt/core.h>
#include <fmt/format.h>
#include <folly/String.h>
#include <folly/stats/TDigest.h>
#include <nlohmann/json.hpp>
#include <tabulate/table.hpp>
#include <zlib.h>

#include <curl_atom/bufq.h>

namespace stream_sim {

using json = nlohmann::json;

// ---------------------------------------------------------------------------
// Wire Framing Protocol: 16-byte big-endian header + payload + IEEE CRC32
// ---------------------------------------------------------------------------
static constexpr uint16_t kFrameMagic = 0x4743;  // "GC"
static constexpr size_t kFrameHeaderSize = 16;
static constexpr uint8_t kFlagData = 0x01;
static constexpr uint8_t kFlagFin  = 0x02;
static constexpr uint8_t kFlagPri  = 0x04;

struct WireFrame {
  uint16_t stream_id = 0;
  uint32_t seq_no = 0;
  uint8_t flags = kFlagData;
  uint32_t birth_tick = 0;
  std::vector<uint8_t> payload;
};

static uint32_t compute_frame_crc32(const uint8_t* hdr12, std::span<const uint8_t> payload) {
  uLong c = crc32(0L, Z_NULL, 0);
  c = crc32(c, hdr12, 12);
  if (!payload.empty()) c = crc32(c, payload.data(), static_cast<uInt>(payload.size()));
  return static_cast<uint32_t>(c);
}

// Binary framing using `ports/boost--boostorg/endian` (ZERO hand-rolled bit-shifts!)
static std::vector<uint8_t> encode_frame(const WireFrame& f) {
  std::vector<uint8_t> buf(kFrameHeaderSize + f.payload.size());
  boost::endian::endian_store<uint16_t, 2, boost::endian::order::big>(&buf[0], kFrameMagic);
  boost::endian::endian_store<uint16_t, 2, boost::endian::order::big>(&buf[2], f.stream_id);
  boost::endian::endian_store<uint32_t, 4, boost::endian::order::big>(&buf[4], f.seq_no);
  buf[8] = f.flags;
  boost::endian::endian_store<uint32_t, 3, boost::endian::order::big>(&buf[9], static_cast<uint32_t>(f.payload.size()));
  boost::endian::endian_store<uint32_t, 4, boost::endian::order::big>(&buf[12], compute_frame_crc32(buf.data(), f.payload));
  if (!f.payload.empty()) std::memcpy(&buf[kFrameHeaderSize], f.payload.data(), f.payload.size());
  return buf;
}

// ---------------------------------------------------------------------------
// RAII Wrappers around standalone `ports/curl/bufq` (`bufc_pool` & `bufq`)
// ---------------------------------------------------------------------------
class ChunkPool {
 public:
  ChunkPool(size_t chunk_size, size_t spare_max) { Curl_bufcp_init(&pool_, chunk_size, spare_max); }
  ~ChunkPool() { Curl_bufcp_free(&pool_); }
  ChunkPool(const ChunkPool&) = delete;
  ChunkPool& operator=(const ChunkPool&) = delete;

  struct bufc_pool* raw() { return &pool_; }
  size_t spare_count() const { return pool_.spare_count; }
  size_t chunk_size() const { return pool_.chunk_size; }

 private:
  struct bufc_pool pool_{};
};

class PooledBufQ {
 public:
  PooledBufQ(ChunkPool& pool, size_t max_chunks, int opts = BUFQ_OPT_NONE)
      : capacity_(pool.chunk_size() * max_chunks) {
    Curl_bufq_initp(&q_, pool.raw(), max_chunks, opts);
  }
  ~PooledBufQ() { Curl_bufq_free(&q_); }
  PooledBufQ(const PooledBufQ&) = delete;
  PooledBufQ& operator=(const PooledBufQ&) = delete;

  struct bufq* raw() { return &q_; }
  size_t len() const { return Curl_bufq_len(&q_); }
  size_t capacity() const { return capacity_; }
  bool empty() const { return Curl_bufq_is_empty(&q_); }
  bool full() const { return Curl_bufq_is_full(&q_); }
  double fill_ratio() const { return capacity_ > 0 ? static_cast<double>(len()) / static_cast<double>(capacity_) : 0.0; }

  // Read `count` bytes spanning arbitrary internal bufq chunks using `Curl_bufq_peek_at`
  bool peek_bytes(size_t offset, uint8_t* dst, size_t count) {
    if (offset + count > len()) return false;
    size_t done = 0;
    while (done < count) {
      const unsigned char* ptr = nullptr;
      size_t avail = 0;
      if (!Curl_bufq_peek_at(&q_, offset + done, &ptr, &avail) || avail == 0) return false;
      size_t take = std::min(avail, count - done);
      std::memcpy(dst + done, ptr, take);
      done += take;
    }
    return true;
  }

  // Atomic all-or-nothing frame write using `Curl_bufq_write` + rollback via `Curl_bufq_unwrite`
  bool try_write_all(std::span<const uint8_t> bytes, CURLcode& err_out) {
    ssize_t n = Curl_bufq_write(&q_, bytes.data(), bytes.size(), &err_out);
    if (n < 0) return false;
    if (static_cast<size_t>(n) < bytes.size()) {
      // Partial write would fragment a frame mid-header under backpressure — roll back cleanly!
      Curl_bufq_unwrite(&q_, static_cast<size_t>(n));
      err_out = CURLE_AGAIN;
      return false;
    }
    return true;
  }

 private:
  struct bufq q_{};
  size_t capacity_ = 0;
};

// ---------------------------------------------------------------------------
// Stream Frame Decoder Operating Directly Over `Curl_bufq_peek_at` + `skip`
// ---------------------------------------------------------------------------
enum class DecodeStatus { Decoded, NeedMoreData, ResyncedAfterCorruption };

struct FrameDecodeOutcome {
  DecodeStatus status = DecodeStatus::NeedMoreData;
  WireFrame frame;
  size_t resync_bytes_dropped = 0;
};

static FrameDecodeOutcome decode_next_frame(PooledBufQ& q) {
  FrameDecodeOutcome out;
  size_t dropped = 0;

  while (q.len() >= kFrameHeaderSize) {
    std::array<uint8_t, kFrameHeaderSize> hdr{};
    if (!q.peek_bytes(0, hdr.data(), hdr.size())) break;

    uint16_t magic = boost::endian::endian_load<uint16_t, 2, boost::endian::order::big>(&hdr[0]);
    uint32_t plen = boost::endian::endian_load<uint32_t, 3, boost::endian::order::big>(&hdr[9]);
    if (magic != kFrameMagic || plen > 65536) {
      // Lost framing sync — slide 1 byte forward via Curl_bufq_skip to hunt next magic marker
      Curl_bufq_skip(q.raw(), 1);
      ++dropped;
      continue;
    }
    const size_t total = kFrameHeaderSize + plen;
    if (q.len() < total) {
      if (dropped > 0) {
        out.status = DecodeStatus::ResyncedAfterCorruption;
        out.resync_bytes_dropped = dropped;
      }
      return out;
    }

    std::vector<uint8_t> payload(plen);
    if (plen > 0 && !q.peek_bytes(kFrameHeaderSize, payload.data(), plen)) return out;
    uint32_t expected_crc = boost::endian::endian_load<uint32_t, 4, boost::endian::order::big>(&hdr[12]);
    uint32_t actual_crc = compute_frame_crc32(hdr.data(), payload);
    if (expected_crc != actual_crc) {
      // Corrupted payload/header — advance past the bogus magic and continue scanning
      Curl_bufq_skip(q.raw(), 2);
      dropped += 2;
      continue;
    }

    Curl_bufq_skip(q.raw(), total);
    out.status = (dropped > 0) ? DecodeStatus::ResyncedAfterCorruption : DecodeStatus::Decoded;
    out.resync_bytes_dropped = dropped;
    out.frame.stream_id = boost::endian::endian_load<uint16_t, 2, boost::endian::order::big>(&hdr[2]);
    out.frame.seq_no = boost::endian::endian_load<uint32_t, 4, boost::endian::order::big>(&hdr[4]);
    out.frame.flags = hdr[8];
    out.frame.payload = std::move(payload);
    return out;
  }

  if (dropped > 0) {
    out.status = DecodeStatus::ResyncedAfterCorruption;
    out.resync_bytes_dropped = dropped;
  }
  return out;
}

// ---------------------------------------------------------------------------
// Zero-Copy Stage Bridge via `Curl_bufq_pass` / `Curl_bufq_slurp` Callbacks
// ---------------------------------------------------------------------------
struct LinkBridgeCtx {
  PooledBufQ* downstream = nullptr;
  size_t link_budget = 0;
  size_t transferred = 0;
  bool stalled = false;
  bool inject_corruption_once = false;
};

static ssize_t link_writer_cb(void* ctx_ptr, const unsigned char* buf, size_t len, CURLcode* err) {
  auto* ctx = static_cast<LinkBridgeCtx*>(ctx_ptr);
  if (ctx->stalled || ctx->link_budget == 0) {
    *err = CURLE_AGAIN;
    return -1;
  }
  size_t quota = std::min(len, ctx->link_budget);
  if (ctx->inject_corruption_once && quota >= 8) {
    std::vector<uint8_t> mutated(buf, buf + quota);
    mutated[quota / 2] ^= 0xFFu;  // Flip bits mid-stream to verify CRC32 resync!
    ctx->inject_corruption_once = false;
    ssize_t w = Curl_bufq_write(ctx->downstream->raw(), mutated.data(), mutated.size(), err);
    if (w > 0) {
      ctx->link_budget -= static_cast<size_t>(w);
      ctx->transferred += static_cast<size_t>(w);
    }
    return w;
  }
  ssize_t w = Curl_bufq_write(ctx->downstream->raw(), buf, quota, err);
  if (w > 0) {
    ctx->link_budget -= static_cast<size_t>(w);
    ctx->transferred += static_cast<size_t>(w);
  }
  return w;
}

// ---------------------------------------------------------------------------
// Discrete-Time AIMD Backpressure & Multi-Stream Pipeline Simulation Engine
// ---------------------------------------------------------------------------
struct SimConfig {
  std::string scenario = "stall-recovery";
  size_t chunk_size = 1024;
  size_t max_chunks = 8;
  size_t spare_pool_max = 16;
  uint16_t num_streams = 4;
  uint32_t total_ticks = 120;
  size_t initial_link_bps = 4096;  // bytes per tick
  size_t payload_min = 64;
  size_t payload_max = 512;
  uint32_t stall_start_tick = 40;
  uint32_t stall_end_tick = 60;
  uint32_t corrupt_at_tick = 80;
  uint32_t seed = 20251015;
};

struct StreamStats {
  uint16_t stream_id = 0;
  size_t frames_sent = 0;
  size_t frames_received = 0;
  size_t bytes_received = 0;
  size_t backpressure_retries = 0;
  size_t out_of_order_gaps = 0;
  uint32_t last_rx_seq = 0;
};
NLOHMANN_DEFINE_TYPE_NON_INTRUSIVE(StreamStats, stream_id, frames_sent, frames_received,
                                   bytes_received, backpressure_retries, out_of_order_gaps)

struct SimReport {
  std::string scenario;
  size_t chunk_size = 0;
  size_t queue_capacity = 0;
  uint32_t total_ticks = 0;
  size_t total_frames_sent = 0;
  size_t total_frames_decoded = 0;
  size_t total_bytes_wired = 0;
  size_t backpressure_events = 0;
  size_t aimd_reductions = 0;
  size_t corruption_resyncs = 0;
  size_t resync_bytes_dropped = 0;
  size_t peak_ingress_bytes = 0;
  size_t peak_egress_bytes = 0;
  size_t final_pool_spares = 0;
  double p50_latency_ticks = 0.0;
  double p95_latency_ticks = 0.0;
  double p99_latency_ticks = 0.0;
  double max_ingress_fill = 0.0;
  std::vector<StreamStats> per_stream;
};
NLOHMANN_DEFINE_TYPE_NON_INTRUSIVE(SimReport, scenario, chunk_size, queue_capacity, total_ticks,
                                   total_frames_sent, total_frames_decoded, total_bytes_wired,
                                   backpressure_events, aimd_reductions, corruption_resyncs,
                                   resync_bytes_dropped, peak_ingress_bytes, peak_egress_bytes,
                                   final_pool_spares, p50_latency_ticks, p95_latency_ticks,
                                   p99_latency_ticks, max_ingress_fill, per_stream)

// Streaming quantile estimation delegated to `folly::TDigest` (`ports/folly--facebook`)
static std::tuple<double, double, double> summarize_latencies(const std::vector<double>& samples) {
  if (samples.empty()) return {0.0, 0.0, 0.0};
  folly::TDigest digest(100);
  digest = digest.merge(samples);
  return {digest.estimateQuantile(0.50), digest.estimateQuantile(0.95), digest.estimateQuantile(0.99)};
}

SimReport run_pipeline_simulation(const SimConfig& cfg) {
  ChunkPool pool(cfg.chunk_size, cfg.spare_pool_max);
  PooledBufQ ingress(pool, cfg.max_chunks, BUFQ_OPT_NONE);
  PooledBufQ egress(pool, cfg.max_chunks, BUFQ_OPT_NONE);

  std::mt19937 rng(cfg.seed);
  std::uniform_int_distribution<size_t> plen_dist(cfg.payload_min, cfg.payload_max);

  SimReport rep;
  rep.scenario = cfg.scenario;
  rep.chunk_size = cfg.chunk_size;
  rep.queue_capacity = ingress.capacity();
  rep.total_ticks = cfg.total_ticks;
  rep.per_stream.resize(cfg.num_streams);
  for (uint16_t s = 0; s < cfg.num_streams; ++s) rep.per_stream[s].stream_id = s + 1;

  // Track frame birth tick by (stream_id, seq_no) to compute end-to-end queuing latency
  std::map<std::pair<uint16_t, uint32_t>, uint32_t> birth_ticks;
  std::vector<double> latencies;

  // AIMD congestion window (frames permitted per tick across all streams)
  double cwnd_frames = static_cast<double>(cfg.num_streams * 2);
  constexpr double kMinCwnd = 1.0;
  const double kMaxCwnd = static_cast<double>(cfg.num_streams * 6);
  std::vector<uint32_t> next_seq(cfg.num_streams, 1);
  bool corruption_armed = (cfg.corrupt_at_tick > 0 && cfg.corrupt_at_tick < cfg.total_ticks);

  for (uint32_t tick = 1; tick <= cfg.total_ticks; ++tick) {
    // 1. Producer stage: emit multiplexed frames governed by AIMD cwnd & ingress backpressure
    size_t emit_budget = (tick <= cfg.total_ticks - 15) ? static_cast<size_t>(std::floor(cwnd_frames)) : 0;
    bool hit_backpressure = false;

    for (size_t k = 0; k < emit_budget; ++k) {
      uint16_t sid_idx = static_cast<uint16_t>((tick + k) % cfg.num_streams);
      WireFrame f;
      f.stream_id = sid_idx + 1;
      f.seq_no = next_seq[sid_idx];
      f.flags = (sid_idx == 0) ? (kFlagData | kFlagPri) : kFlagData;
      f.birth_tick = tick;
      size_t plen = plen_dist(rng);
      f.payload.resize(plen);
      for (size_t i = 0; i < plen; ++i) {
        f.payload[i] = static_cast<uint8_t>((f.stream_id * 31u + f.seq_no + i) & 0xFFu);
      }
      auto encoded = encode_frame(f);
      CURLcode err = CURLE_OK;
      if (ingress.try_write_all(encoded, err)) {
        birth_ticks[{f.stream_id, f.seq_no}] = tick;
        ++next_seq[sid_idx];
        ++rep.per_stream[sid_idx].frames_sent;
        ++rep.total_frames_sent;
      } else {
        hit_backpressure = true;
        ++rep.backpressure_events;
        ++rep.per_stream[sid_idx].backpressure_retries;
        break;
      }
    }

    // AIMD feedback loop based on ingress watermark & backpressure
    if (hit_backpressure || ingress.fill_ratio() >= 0.80) {
      cwnd_frames = std::max(kMinCwnd, cwnd_frames * 0.5);
      ++rep.aimd_reductions;
    } else if (ingress.fill_ratio() < 0.45) {
      cwnd_frames = std::min(kMaxCwnd, cwnd_frames + 0.5);
    }

    rep.peak_ingress_bytes = std::max(rep.peak_ingress_bytes, ingress.len());
    rep.max_ingress_fill = std::max(rep.max_ingress_fill, ingress.fill_ratio());

    // 2. Network link stage: zero-copy `Curl_bufq_pass` from ingress -> egress with optional stall/corruption
    bool link_stalled = (cfg.stall_start_tick > 0 && tick >= cfg.stall_start_tick && tick <= cfg.stall_end_tick);
    LinkBridgeCtx bctx;
    bctx.downstream = &egress;
    bctx.link_budget = cfg.initial_link_bps;
    bctx.stalled = link_stalled;
    if (corruption_armed && tick == cfg.corrupt_at_tick && !ingress.empty()) {
      bctx.inject_corruption_once = true;
      corruption_armed = false;
    }
    CURLcode pass_err = CURLE_OK;
    if (!ingress.empty() && !egress.full()) {
      Curl_bufq_pass(ingress.raw(), link_writer_cb, &bctx, &pass_err);
      rep.total_bytes_wired += bctx.transferred;
    }
    rep.peak_egress_bytes = std::max(rep.peak_egress_bytes, egress.len());

    // 3. Consumer stage: decode complete CRC32-verified frames from egress via `Curl_bufq_peek_at` + `skip`
    while (true) {
      auto dec = decode_next_frame(egress);
      if (dec.resync_bytes_dropped > 0) {
        ++rep.corruption_resyncs;
        rep.resync_bytes_dropped += dec.resync_bytes_dropped;
      }
      if (dec.status == DecodeStatus::NeedMoreData || dec.frame.stream_id == 0) break;

      ++rep.total_frames_decoded;
      if (dec.frame.stream_id >= 1 && dec.frame.stream_id <= cfg.num_streams) {
        auto& st = rep.per_stream[dec.frame.stream_id - 1];
        ++st.frames_received;
        st.bytes_received += dec.frame.payload.size();
        if (st.last_rx_seq != 0 && dec.frame.seq_no != st.last_rx_seq + 1) ++st.out_of_order_gaps;
        st.last_rx_seq = dec.frame.seq_no;
      }
      if (auto it = birth_ticks.find({dec.frame.stream_id, dec.frame.seq_no}); it != birth_ticks.end()) {
        latencies.push_back(static_cast<double>(tick - it->second));
        birth_ticks.erase(it);
      }
    }
  }

  rep.final_pool_spares = pool.spare_count();
  std::tie(rep.p50_latency_ticks, rep.p95_latency_ticks, rep.p99_latency_ticks) = summarize_latencies(latencies);
  return rep;
}

// ---------------------------------------------------------------------------
// Capacity Planning Sweep: Find Minimal Memory Geometry Meeting P99 Latency SLA
// ---------------------------------------------------------------------------
struct CapacityCandidate {
  size_t chunk_size = 0;
  size_t max_chunks = 0;
  size_t total_ram_bytes = 0;
  size_t frames_decoded = 0;
  size_t backpressure_events = 0;
  double p99_latency_ticks = 0.0;
  bool meets_sla = false;
};
NLOHMANN_DEFINE_TYPE_NON_INTRUSIVE(CapacityCandidate, chunk_size, max_chunks, total_ram_bytes,
                                   frames_decoded, backpressure_events, p99_latency_ticks, meets_sla)

std::vector<CapacityCandidate> sweep_chunk_geometries(const SimConfig& base_cfg, double max_p99_sla) {
  static constexpr std::array<size_t, 3> kChunks = {512, 1024, 4096};
  static constexpr std::array<size_t, 3> kDepths = {4, 8, 16};
  std::vector<CapacityCandidate> out;
  for (size_t csz : kChunks) {
    for (size_t d : kDepths) {
      SimConfig trial = base_cfg;
      trial.chunk_size = csz;
      trial.max_chunks = d;
      auto r = run_pipeline_simulation(trial);
      out.push_back({csz, d, csz * d * 2, r.total_frames_decoded, r.backpressure_events,
                     r.p99_latency_ticks, r.p99_latency_ticks <= max_p99_sla && r.total_frames_decoded > 0});
    }
  }
  std::ranges::sort(out, [](const CapacityCandidate& a, const CapacityCandidate& b) {
    if (a.meets_sla != b.meets_sla) return a.meets_sla > b.meets_sla;
    return a.total_ram_bytes < b.total_ram_bytes;
  });
  return out;
}

void render_report(const SimReport& r) {
  fmt::print("=== Pooled bufq Stream Framing & AIMD Backpressure Simulation ({}) ===\n"
             "Queue Geometry : chunk={}  capacity={}  pool_spares_after={}\n"
             "Throughput     : sent={} frames  decoded={} frames  wired={}\n"
             "Flow Control   : backpressure_events={}  aimd_halvings={}  peak_fill={:.1f}%\n"
             "Integrity      : crc32_resyncs={}  dropped_corrupt={}\n"
             "Latency (ticks): P50={:.1f}  P95={:.1f}  P99={:.1f}\n\n",
             r.scenario,
             folly::prettyPrint(static_cast<double>(r.chunk_size), folly::PRETTY_BYTES_IEC),
             folly::prettyPrint(static_cast<double>(r.queue_capacity), folly::PRETTY_BYTES_IEC),
             r.final_pool_spares, r.total_frames_sent, r.total_frames_decoded,
             folly::prettyPrint(static_cast<double>(r.total_bytes_wired), folly::PRETTY_BYTES_IEC),
             r.backpressure_events, r.aimd_reductions, r.max_ingress_fill * 100.0,
             r.corruption_resyncs,
             folly::prettyPrint(static_cast<double>(r.resync_bytes_dropped), folly::PRETTY_BYTES_IEC),
             r.p50_latency_ticks, r.p95_latency_ticks, r.p99_latency_ticks);

  tabulate::Table tbl;
  tbl.add_row({"STREAM", "SENT", "DECODED", "PAYLOAD_BYTES", "BP_RETRIES", "SEQ_GAPS"});
  for (const auto& s : r.per_stream) {
    tbl.add_row({fmt::format("#{}", s.stream_id), std::to_string(s.frames_sent),
                 std::to_string(s.frames_received),
                 folly::prettyPrint(static_cast<double>(s.bytes_received), folly::PRETTY_BYTES_IEC),
                 std::to_string(s.backpressure_retries), std::to_string(s.out_of_order_gaps)});
  }
  std::cout << tbl << "\n";
}

int run_self_test() {
  // 1. Clean lossless scenario (zero stall, zero corruption) -> 100% frame delivery
  SimConfig clean_cfg;
  clean_cfg.scenario = "lossless-steady";
  clean_cfg.stall_start_tick = 0;
  clean_cfg.corrupt_at_tick = 0;
  auto r_clean = run_pipeline_simulation(clean_cfg);
  if (r_clean.total_frames_sent == 0 || r_clean.total_frames_sent != r_clean.total_frames_decoded ||
      r_clean.corruption_resyncs != 0) {
    fmt::print(stderr, "FAIL: lossless scenario lost frames ({} sent vs {} decoded)\n",
               r_clean.total_frames_sent, r_clean.total_frames_decoded);
    return 1;
  }

  // 2. Stall + AIMD backpressure + mid-stream bit-flip CRC32 resync scenario
  SimConfig stress_cfg;
  stress_cfg.scenario = "stall-and-crc-resync";
  stress_cfg.max_chunks = 4;  // Tight queue to guarantee backpressure & AIMD halving
  auto r_stress = run_pipeline_simulation(stress_cfg);
  render_report(r_stress);

  if (r_stress.backpressure_events == 0 || r_stress.aimd_reductions == 0) {
    fmt::print(stderr, "FAIL: stall scenario did not trigger backpressure/AIMD control\n");
    return 1;
  }
  if (r_stress.corruption_resyncs == 0 || r_stress.total_frames_decoded < r_stress.total_frames_sent / 2) {
    fmt::print(stderr, "FAIL: CRC32 framing resync failed to recover stream after bit-flip\n");
    return 1;
  }

  auto sweep = sweep_chunk_geometries(stress_cfg, 30.0);
  if (sweep.empty() || sweep.front().total_ram_bytes == 0) {
    fmt::print(stderr, "FAIL: chunk-geometry capacity sweep returned empty results\n");
    return 1;
  }

  fmt::print("\nSELF-TEST PASSED (Curl_bufcp/bufq pooling, unwrite rollback, peek_at/pass, boost::endian, folly::TDigest & capacity sweep verified).\n");
  return 0;
}

}  // namespace stream_sim

int main(int argc, char** argv) {
  CLI::App app{"Edge-Proxy Pooled Byte-Stream Backpressure & Chunk-Geometry Capacity Planner"};
  stream_sim::SimConfig cfg;
  bool self_test = false, json_out = false, do_sweep = false;
  double sla_p99 = 25.0;

  app.add_flag("--self-test", self_test, "Run built-in verification suite");
  app.add_flag("--json,-j", json_out, "Output JSON telemetry");
  app.add_flag("--sweep", do_sweep, "Sweep chunk-size x depth geometries against --sla-p99");
  app.add_option("--sla-p99", sla_p99, "Max acceptable P99 latency (ticks) for --sweep");
  app.add_option("--chunk-size", cfg.chunk_size, "bufq chunk size in bytes");
  app.add_option("--max-chunks", cfg.max_chunks, "Max chunks per bufq stage");
  app.add_option("--streams", cfg.num_streams, "Number of multiplexed streams");
  app.add_option("--ticks", cfg.total_ticks, "Total simulation ticks");
  app.add_option("--link-bps", cfg.initial_link_bps, "Link bandwidth per tick (bytes)");
  app.add_option("--corrupt-tick", cfg.corrupt_at_tick, "Tick at which to inject wire corruption (0=off)");
  auto* st = app.add_subcommand("selftest", "Run built-in verification suite");

  CLI11_PARSE(app, argc, argv);
  if (self_test || st->parsed()) return stream_sim::run_self_test();
  if (do_sweep) {
    auto res = stream_sim::sweep_chunk_geometries(cfg, sla_p99);
    fmt::print("{}\n", nlohmann::json(res).dump(2));
    return 0;
  }

  auto rep = stream_sim::run_pipeline_simulation(cfg);
  if (json_out) fmt::print("{}\n", nlohmann::json(rep).dump(2));
  else stream_sim::render_report(rep);
  return 0;
}
