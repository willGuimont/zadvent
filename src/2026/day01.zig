const std = @import("std");
const arrays = @import("lib").algo.arrays;

var buf: [2048]u8 = undefined;
const IdsHashMap = std.AutoHashMap(u32, u32);
const Entry = struct {
    key: u32,
    value: u32,
};

fn greaterThanByValue(_: void, a: Entry, b: Entry) bool {
    return a.value > b.value;
}

fn lessThanByValue(_: void, a: Entry, b: Entry) bool {
    return a.value < b.value;
}

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var ids = IdsHashMap.init(gpa);
    defer ids.deinit();

    var it = std.mem.splitScalar(u8, input, '\n');
    while (it.next()) |s| {
        if (s.len == 0) continue;
        const id = try std.fmt.parseInt(u32, s, 10);
        const k = try ids.getOrPutValue(id, 0);
        k.value_ptr.* += 1;
    }

    const entries = try gpa.alloc(Entry, ids.count());
    defer gpa.free(entries);

    var eit = ids.iterator();
    var i: usize = 0;
    while (eit.next()) |kv| : (i += 1) {
        entries[i] = .{ .key = kv.key_ptr.*, .value = kv.value_ptr.* };
    }

    const top_k = arrays.quickselect(Entry, entries, 3, {}, greaterThanByValue);
    const result = @as(u64, top_k[0].key) * top_k[1].key * top_k[2].key;

    return std.fmt.bufPrint(&buf, "{d}", .{result}) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var ids = IdsHashMap.init(gpa);
    defer ids.deinit();

    var it = std.mem.splitScalar(u8, input, '\n');
    while (it.next()) |s| {
        if (s.len == 0) continue;
        const id = try std.fmt.parseInt(u32, s, 10);
        const k = try ids.getOrPutValue(id, 0);
        k.value_ptr.* += 1;
    }

    const entries = try gpa.alloc(Entry, ids.count());
    defer gpa.free(entries);

    var eit = ids.iterator();
    var i: usize = 0;
    while (eit.next()) |kv| : (i += 1) {
        entries[i] = .{ .key = kv.key_ptr.*, .value = kv.value_ptr.* };
    }

    const top_k = arrays.quickselect(Entry, entries, 3, {}, lessThanByValue);
    const result = @as(u64, top_k[0].key) * top_k[1].key * top_k[2].key;

    return std.fmt.bufPrint(&buf, "{d}", .{result}) catch "error";
}
