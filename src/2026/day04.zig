const std = @import("std");

var buf: [2048]u8 = undefined;
const min_code: usize = 2;
const max_code: usize = 10;
const max_len_full: usize = 20000;
const max_code_full: usize = 20000;

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    _ = gpa;

    var sum: usize = 0;
    var it = std.mem.splitScalar(u8, input, '\n');
    while (it.next()) |line| {
        if (line.len == 0) continue;

        inst_for: for (1..max_code + 1) |n| {
            var instructions: [max_code]u8 = @splat('?');
            for (line, 0..) |c, i| {
                if (c == '?') continue;
                const ii = i % n;
                const inst = instructions[ii];
                if (inst == '?') {
                    // No prior constraint
                    instructions[ii] = c;
                } else {
                    // Check for conflict
                    if (inst != c) {
                        continue :inst_for;
                    }
                }
            }
            sum += n;
            break :inst_for;
        }
    }
    return std.fmt.bufPrint(&buf, "{d}", .{sum}) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    _ = gpa;

    var full_input: [20000]u8 = undefined;
    const delta = std.mem.replace(u8, input, "\n", "", &full_input);
    const clean_input = full_input[0 .. input.len - delta];

    var output: usize = 0;
    inst_for: for (1..max_code_full + 1) |n| {
        var instructions: [max_len_full]u8 = undefined;
        @memset(instructions[0..n], '?');
        var i: usize = 0;
        for (clean_input) |c| {
            defer {
                i += 1;
                // i mod n
                if (i == n) i = 0;
            }
            if (c == '?') continue;
            if (i == n) i = 0;
            const inst = instructions[i];
            if (inst == '?') {
                // No prior constraint
                instructions[i] = c;
            } else {
                // Check for conflict
                if (inst != c) {
                    continue :inst_for;
                }
            }
        }
        output = n;
        break :inst_for;
    }
    return std.fmt.bufPrint(&buf, "{d}", .{output}) catch "error";
}
