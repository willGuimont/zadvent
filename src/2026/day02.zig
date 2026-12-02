const std = @import("std");

var buf: [2048]u8 = undefined;

const waypoints: []const u8 = "roygbv";
// g(3) to v(5): g -> b -> v                     (total 2)
// 2 = 5 - 3
// g(3) to r(0): g -> b -> v -> r                (total 3)
// 3 = 6 - 3 + 0
// g(3) to o(1): g -> b -> v -> r -> o           (total 4)
// 4 = 6 - 3 + 1
// g(3) to g(3): g -> b -> v -> r -> o -> y -> g (total 6)
// 6 = 6 - 3 + 3
const waypoint_map = std.StaticStringMap(usize).initComptime(.{
    .{ "r", 0 },
    .{ "o", 1 },
    .{ "y", 2 },
    .{ "g", 3 },
    .{ "b", 4 },
    .{ "v", 5 },
});
var str: [1]u8 = @splat(0);
const waypoints_farthest: []const u8 = "rvbgyo";

pub fn part1(input: []const u8) ![]const u8 {
    var pos: usize = 0;
    var dist: usize = 0;
    for (input) |c| {
        if (c == '\n') continue;
        str[0] = c;
        const next_pos = waypoint_map.get(&str).?;
        if (next_pos > pos) {
            dist += next_pos - pos;
        } else {
            dist += waypoints.len - pos + next_pos;
        }
        pos = next_pos;
    }
    return std.fmt.bufPrint(&buf, "{d}", .{dist}) catch "error";
}

pub fn part2(input: []const u8) ![]const u8 {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    var moves = std.AutoHashMap(u8, usize).init(allocator);
    for (input) |i| {
        const entry = try moves.getOrPutValue(i, 0);
        entry.value_ptr.* += 1;
    }

    var dist: usize = 0;
    var pos: usize = 0;
    for (waypoints_farthest) |w| {
        var num_moves = moves.get(w) orelse 0;
        // First move
        if (num_moves > 0) {
            str[0] = w;
            const next_pos = waypoint_map.get(&str).?;
            if (next_pos > pos) {
                dist += next_pos - pos;
            } else {
                dist += waypoints.len - pos + next_pos;
            }
            pos = next_pos;
            num_moves -= 1;
        }
        // Rest of the moves
        dist += waypoints.len * num_moves;
    }

    return std.fmt.bufPrint(&buf, "{d}", .{dist}) catch "error";
}
