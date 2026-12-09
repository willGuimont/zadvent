const std = @import("std");

var buf: [2048]u8 = undefined;

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    _ = gpa;

    var dial: i32 = 50;
    var num_zeros: i32 = 0;

    var it = std.mem.splitScalar(u8, input, '\n');
    while (it.next()) |s| {
        if (s.len == 0) continue;
        const sign: i32 = switch (s[0]) {
            'L' => -1,
            'R' => 1,
            else => return error.InvalidInput,
        };
        const n = try std.fmt.parseInt(i32, s[1..], 10);
        dial += n * sign;
        dial = @mod(dial, 100);
        if (dial == 0) {
            num_zeros += 1;
        }
    }
    return std.fmt.bufPrint(&buf, "{d}", .{num_zeros}) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    _ = gpa;

    var dial: i32 = 50;
    var num_zeros: i32 = 0;

    var it = std.mem.splitScalar(u8, input, '\n');
    while (it.next()) |s| {
        if (s.len == 0) continue;
        const sign: i32 = switch (s[0]) {
            'L' => -1,
            'R' => 1,
            else => return error.InvalidInput,
        };
        const n = try std.fmt.parseInt(i32, s[1..], 10);
        num_zeros += @divTrunc(n, 100);
        const remainder = @mod(n, 100);
        const next = dial + sign * remainder;
        if (sign > 0 and next >= 100) num_zeros += 1;
        if (sign < 0 and dial > 0 and next <= 0) num_zeros += 1;
        dial = @mod(next, 100);
    }
    return std.fmt.bufPrint(&buf, "{d}", .{num_zeros}) catch "error";
}
