const std = @import("std");
const builtin = @import("builtin");

pub fn main() !void {
    var gpa = std.heap.DebugAllocator(.{}){};
    defer _ = gpa.deinit();
    const alloc = gpa.allocator();

    // std-core: base64 + std-fmt
    var b64buf: [16]u8 = undefined;
    const b64 = std.base64.standard.Encoder.encode(&b64buf, "abc");
    std.debug.print("b64={s}\n", .{b64});

    // std-crypto: MD5("abc") -> hex via std-fmt
    var out: [16]u8 = undefined;
    std.crypto.hash.Md5.hash("abc", &out, .{});
    std.debug.print("md5={x}\n", .{out});

    // std-json round-trip
    const parsed = try std.json.parseFromSlice(std.json.Value, alloc, "{\"a\":[1,2,3]}", .{});
    defer parsed.deinit();
    std.debug.print("json_a_len={d}\n", .{parsed.value.object.get("a").?.array.items.len});

    // std-zon
    var zdiag = std.zon.parse.Diagnostics{ .errors = &.{} };
    const zon = try std.zon.parse.fromSlice(struct { x: i32 }, .{
        .gpa = alloc,
        .arena = alloc,
        .source = ".{ .x = 42 }",
        .diagnostics = &zdiag,
    });
    std.debug.print("zon_x={d}\n", .{zon.x});

    // std-leb128: uleb128(624485) == E5 8E 26
    var lebbuf: [3]u8 = undefined;
    std.leb.writeUnsignedFixed(3, &lebbuf, 624485);
    std.debug.print("leb={x}{x}{x}\n", .{ lebbuf[0], lebbuf[1], lebbuf[2] });

    // std-uri
    const uri = try std.Uri.parse("https://ziglang.org:443/download");
    const host = switch (uri.host.?) {
        .raw => |r| r,
        .percent_encoded => |p| p,
    };
    std.debug.print("uri_host={s}\n", .{host});

    // std-semver
    const v = try std.SemanticVersion.parse("1.2.3-rc.1");
    std.debug.print("semver={d}.{d}.{d}\n", .{ v.major, v.minor, v.patch });

    // std-containers + std-core containers
    var list = std.ArrayList(u32).empty;
    defer list.deinit(alloc);
    try list.append(alloc, 7);
    var map = std.HashMap(u32, u32, std.hash_map.AutoContext(u32), 80).init(alloc);
    defer map.deinit();
    try map.put(1, 2);
    std.debug.print("list0={d} map1={d}\n", .{ list.items[0], map.get(1).? });

    // std-thread: spawn + join
    var flag: u32 = 0;
    const t = try std.Thread.spawn(.{}, struct {
        fn run(p: *u32) void {
            p.* = 99;
        }
    }.run, .{&flag});
    t.join();
    std.debug.print("thread={d}\n", .{flag});

    std.debug.print("zig_kat_ok arch={s}\n", .{@tagName(builtin.cpu.arch)});
}
