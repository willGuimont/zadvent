const std = @import("std");

var buf: [2048]u8 = undefined;
const IdsHashMap = std.AutoHashMap(u64, u64);
const Entry = struct {
    key: u64,
    value: u64,
};

fn lessThanByValue(_: void, a: Entry, b: Entry) bool {
    return a.value < b.value;
}

pub fn part1(input: []const u8) ![]const u8 {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    var ids = IdsHashMap.init(allocator);
    defer ids.deinit();

    var it = std.mem.splitScalar(u8, input, '\n');
    while (it.next()) |s| {
        if (s.len == 0) continue;
        const id = try std.fmt.parseInt(u64, s, 10);
        const k = try ids.getOrPutValue(id, 0);
        k.value_ptr.* += 1;
    }

    const entries = try allocator.alloc(Entry, ids.count());
    defer allocator.free(entries);

    var eit = ids.iterator();
    var i: usize = 0;
    while (eit.next()) |kv| : (i += 1) {
        entries[i] = .{ .key = kv.key_ptr.*, .value = kv.value_ptr.* };
    }

    std.mem.sort(Entry, entries, {}, lessThanByValue);

    const count = entries.len;
    const m1 = entries[count - 1].key;
    const m2 = entries[count - 2].key;
    const m3 = entries[count - 3].key;
    const result = m1 * m2 * m3;

    return std.fmt.bufPrint(&buf, "{d}", .{result}) catch "error";
}

pub fn part2(input: []const u8) ![]const u8 {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    var ids = IdsHashMap.init(allocator);
    defer ids.deinit();

    var it = std.mem.splitScalar(u8, input, '\n');
    while (it.next()) |s| {
        if (s.len == 0) continue;
        const id = try std.fmt.parseInt(u64, s, 10);
        const k = try ids.getOrPutValue(id, 0);
        k.value_ptr.* += 1;
    }

    const entries = try allocator.alloc(Entry, ids.count());
    defer allocator.free(entries);

    var eit = ids.iterator();
    var i: usize = 0;
    while (eit.next()) |kv| : (i += 1) {
        entries[i] = .{ .key = kv.key_ptr.*, .value = kv.value_ptr.* };
    }

    std.mem.sort(Entry, entries, {}, lessThanByValue);

    const m1 = entries[0].key;
    const m2 = entries[1].key;
    const m3 = entries[2].key;
    const result = m1 * m2 * m3;

    return std.fmt.bufPrint(&buf, "{d}", .{result}) catch "error";
}
