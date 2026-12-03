const std = @import("std");
const multidim_array = @import("lib").ds.multidim_array;

var buf: [2048]u8 = undefined;
const max_size: usize = 141;
const max_tree: usize = 1600;

const Vec2 = struct {
    x: i32,
    y: i32,
};

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    var forest: [max_tree]Vec2 = undefined;
    var tree_count: usize = 0;
    var trees = std.AutoHashMap(Vec2, usize).init(gpa);
    defer trees.deinit();

    var itrow = std.mem.splitScalar(u8, input[0 .. input.len - 1], '\n');
    var irow: usize = 0;
    while (itrow.next()) |row| : (irow += 1) {
        for (row, 0..) |c, icol| {
            if (c == '#') {
                const pos: Vec2 = .{ .x = @intCast(irow), .y = @intCast(icol) };
                forest[tree_count] = pos;
                try trees.put(pos, tree_count);
                tree_count += 1;
            }
        }
    }

    // Find opposite corners (p1.x, p1.y) and (p2.x, p2.y)
    // such that the corners (p1.x, p2.y) and (p2.x, p1.y) also exist
    var num_squares: usize = 0;
    for (0..tree_count) |i| {
        const p1 = forest[i];
        for (i + 1..tree_count) |j| {
            const p2 = forest[j];

            // Avoid 0 width or 0 height squares
            if (p1.x == p2.x or p1.y == p2.y) continue;
            const dx = @abs(p2.x - p1.x);
            const dy = @abs(p2.y - p1.y);
            // Ensure square
            if (dx != dy) continue;

            const p3: Vec2 = .{ .x = p1.x, .y = p2.y };
            const t3 = trees.get(p3) orelse continue;
            if (t3 > j) continue; // Avoid counting squares multiple times

            const p4: Vec2 = .{ .x = p2.x, .y = p1.y };
            const t4 = trees.get(p4) orelse continue;
            if (t4 > j) continue; // Avoid counting squares multiple times

            num_squares += 1;
        }
    }

    return std.fmt.bufPrint(&buf, "{d}", .{num_squares}) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    var forest: [max_tree]Vec2 = undefined;
    var tree_count: usize = 0;
    var trees = std.AutoHashMap(Vec2, usize).init(gpa);
    defer trees.deinit();

    var itrow = std.mem.splitScalar(u8, input[0 .. input.len - 1], '\n');
    var irow: usize = 0;
    while (itrow.next()) |row| : (irow += 1) {
        for (row, 0..) |c, icol| {
            if (c == '#') {
                const pos: Vec2 = .{ .x = @intCast(irow), .y = @intCast(icol) };
                forest[tree_count] = pos;
                try trees.put(pos, tree_count);
                tree_count += 1;
            }
        }
    }

    var num_squares: usize = 0;
    for (0..tree_count) |i| {
        const p1 = forest[i];
        for (i + 1..tree_count) |j| {
            const p2 = forest[j];

            const dx: i32 = p2.x - p1.x;
            const dy: i32 = p2.y - p1.y;

            // Find p3 with perpendicular delta
            const p3: Vec2 = .{ .x = p1.x - dy, .y = p1.y + dx };
            const t3 = trees.get(p3) orelse continue;
            if (t3 > j) continue; // Avoid counting squares multiple times

            // Then find p4 by adding delta to p3
            const p4: Vec2 = .{ .x = p3.x + dx, .y = p3.y + dy };
            const t4 = trees.get(p4) orelse continue;
            if (t4 > j) continue; // Avoid counting squares multiple times

            num_squares += 1;
        }
    }

    return std.fmt.bufPrint(&buf, "{d}", .{num_squares}) catch "error";
}
