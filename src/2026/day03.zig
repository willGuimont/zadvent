const std = @import("std");
const multidim_array = @import("lib").ds.multidim_array;

var buf: [2048]u8 = undefined;
const max_size: usize = 141;
const max_tree: usize = 1600;

const Vec2 = struct {
    x: usize,
    y: usize,
};

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    _ = gpa;
    
    var forest: [max_tree]Vec2 = undefined;
    var tree_count: usize = 0;
    var trees: [max_size][max_size]bool = @splat(@splat(false));

    var itrow = std.mem.splitScalar(u8, input[0 .. input.len - 1], '\n');
    var irow: usize = 0;
    while (itrow.next()) |row| : (irow += 1) {
        for (row, 0..) |c, icol| {
            if (c == '#') {
                forest[tree_count] = .{ .x = irow, .y = icol };
                trees[irow][icol] = true;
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

            // Avoid 0 width/height and counting squares multiple times (only topleft-bottomright)
            if (p2.x <= p1.x or p2.y <= p1.y) continue;
            // Ensure square
            if (p2.x - p1.x != p2.y - p1.y) continue;

            if (!trees[p1.x][p2.y]) continue;
            if (!trees[p2.x][p1.y]) continue;

            num_squares += 1;
        }
    }

    return std.fmt.bufPrint(&buf, "{d}", .{num_squares}) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    _ = gpa;
    
    var forest: [max_tree]Vec2 = undefined;
    var tree_count: usize = 0;
    var trees: [max_size][max_size]bool = @splat(@splat(false));

    var itrow = std.mem.splitScalar(u8, input[0 .. input.len - 1], '\n');
    var irow: usize = 0;
    while (itrow.next()) |row| : (irow += 1) {
        for (row, 0..) |c, icol| {
            if (c == '#') {
                forest[tree_count] = .{ .x = irow, .y = icol };
                trees[irow][icol] = true;
                tree_count += 1;
            }
        }
    }

    var num_squares: usize = 0;
    for (0..tree_count) |i| {
        const p1 = forest[i];
        for (i + 1..tree_count) |j| {
            const p2 = forest[j];

            // Avoid counting squares multiple times
            // dx <= 0 to avoid axis-aligned duplicates (want topleft-bottomright, not topleft-topright)
            if (p2.x <= p1.x or p2.y < p1.y) continue;
            const dx = p2.x - p1.x;
            const dy = p2.y - p1.y;

            // Bounds check for p3 = (p1.x - dy, p1.y + dx) and p4 = (p2.x - dy, p2.y + dx)
            if (p1.x < dy or p2.y + dx >= max_size) continue;

            if (!trees[p1.x - dy][p1.y + dx]) continue;
            if (!trees[p2.x - dy][p2.y + dx]) continue;

            num_squares += 1;
        }
    }

    return std.fmt.bufPrint(&buf, "{d}", .{num_squares}) catch "error";
}
