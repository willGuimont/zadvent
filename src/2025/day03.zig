const std = @import("std");

var buf: [2048]u8 = undefined;

pub fn combine(x: i64, y: u8) i64 {
    return 10 * x + y;
}

pub fn findBestJolts(cells: []const u8, comptime n: usize) i64 {
    var state: [n + 1][101]i64 = @splat(@splat(0));
    for (1..n + 1) |chosen| {
        for (chosen..cells.len + 1) |upTo| {
            const skip = state[chosen][upTo - 1];
            const taken = combine(state[chosen - 1][upTo - 1], cells[upTo - 1]);
            state[chosen][upTo] = @max(skip, taken);
        }
    }
    return state[n][cells.len];
}

pub fn solve(input: []const u8, comptime n: usize) ![]const u8 {
    var it = std.mem.splitScalar(u8, input[0 .. input.len - 1], '\n');
    var total_jolts: i64 = 0;
    var digits: [100]u8 = undefined;
    while (it.next()) |s| {
        for (s, 0..) |c, i| {
            if (c < '0' or c > '9') return error.InvalidDigit;
            digits[i] = c - '0';
        }
        total_jolts += findBestJolts(digits[0..s.len], n);
    }
    return std.fmt.bufPrint(&buf, "{d}", .{total_jolts}) catch "error";
}

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    _ = gpa;

    return try solve(input, 2);
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    _ = gpa;

    return try solve(input, 12);
}
