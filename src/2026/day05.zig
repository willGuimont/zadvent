const std = @import("std");
const ArrayQueue = @import("lib").ds.queue.ArrayQueue;

var buf: [2048]u8 = undefined;
const max_button: usize = 9;

const Button = union(enum) {
    append: u64,
    mul: u64,
    div: u64,
    replace: struct { from: [1]u8, to: [1]u8 },
    oct,
    bksp,

    pub fn apply(self: Button, value: u64) !u64 {
        switch (self) {
            .append => |a| {
                if (value == 0) return a;
                return value * 10 + a;
            },
            .mul => |a| {
                return value * a;
            },
            .div => |a| {
                return value / a;
            },
            .replace => |r| {
                var in_buffer: [32]u8 = undefined;
                var out_buffer: [32]u8 = undefined;
                const in_slice = try std.mem.print(&in_buffer, "{d}", .{value});
                _ = std.mem.replace(u8, in_slice, &r.from, &r.to, &out_buffer);
                return try std.fmt.parseInt(u64, out_buffer[0..in_slice.len], 10);
            },
            .oct => {
                var v = value;
                var res: u64 = 0;
                var place: u64 = 1;
                while (v > 0) : (v /= 8) {
                    res += (v % 8) * place;
                    place *= 10;
                }
                return res;
            },
            .bksp => {
                return value / 10;
            },
        }
    }
};

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var buttons: [max_button]Button = undefined;
    var num_buttons: usize = 0;

    const trimmed = std.mem.trim(u8, input, "\n");
    var it = std.mem.splitScalar(u8, trimmed, ' ');
    while (it.next()) |bt| {
        if (bt.len < 3) continue;
        const inner = bt[1 .. bt.len - 1];

        const b: Button = switch (inner[0]) {
            'b' => .bksp,
            'o' => .oct,
            '/' => .{ .div = try std.fmt.parseInt(u64, inner[1..], 10) },
            '*' => .{ .mul = try std.fmt.parseInt(u64, inner[1..], 10) },
            else => if (std.mem.indexOf(u8, inner, "->")) |arrow|
                .{ .replace = .{ .from = .{inner[0]}, .to = .{inner[arrow + 2]} } }
            else
                .{ .append = try std.fmt.parseInt(u64, inner, 10) },
        };

        buttons[num_buttons] = b;
        num_buttons += 1;
    }

    // BFS
    var q = try ArrayQueue(u64).initCapacity(gpa, 100);
    defer q.deinit();
    var visited = std.AutoHashMap(u64, usize).init(gpa);
    defer visited.deinit();

    try q.enqueue(0);
    try visited.put(0, 0);
    while (!q.isEmpty()) {
        const v = q.dequeue() orelse continue;
        const depth = visited.get(v) orelse 0;
        if (depth >= 3) continue;
        for (buttons[0..num_buttons]) |btn| {
            const candidate = try btn.apply(v);
            if (!visited.contains(candidate)) {
                try visited.put(candidate, depth + 1);
                try q.enqueue(candidate);
            }
        }
    }

    var sum: u64 = 0;
    var vit = visited.keyIterator();
    while (vit.next()) |v| {
        sum += v.*;
    }

    return std.fmt.bufPrint(&buf, "{d}", .{sum}) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var buttons: [max_button]Button = undefined;
    var num_buttons: usize = 0;

    const trimmed = std.mem.trim(u8, input, "\n");
    var it = std.mem.splitScalar(u8, trimmed, ' ');
    while (it.next()) |bt| {
        if (bt.len < 3) continue;
        const inner = bt[1 .. bt.len - 1];

        const b: Button = switch (inner[0]) {
            'b' => .bksp,
            'o' => .oct,
            '/' => .{ .div = try std.fmt.parseInt(u64, inner[1..], 10) },
            '*' => .{ .mul = try std.fmt.parseInt(u64, inner[1..], 10) },
            else => if (std.mem.indexOf(u8, inner, "->")) |arrow|
                .{ .replace = .{ .from = .{inner[0]}, .to = .{inner[arrow + 2]} } }
            else
                .{ .append = try std.fmt.parseInt(u64, inner, 10) },
        };

        buttons[num_buttons] = b;
        num_buttons += 1;
    }

    // BFS
    var q = try ArrayQueue(u64).initCapacity(gpa, 100);
    defer q.deinit();
    var visited = std.AutoHashMap(u64, usize).init(gpa);
    defer visited.deinit();

    try q.enqueue(0);
    try visited.put(0, 0);
    while (!q.isEmpty()) {
        const v = q.dequeue() orelse continue;
        const depth = visited.get(v) orelse 0;
        for (buttons[0..num_buttons]) |btn| {
            const candidate = try btn.apply(v);
            if (candidate > 9999) continue;
            if (!visited.contains(candidate)) {
                try visited.put(candidate, depth + 1);
                try q.enqueue(candidate);
            }
        }
    }

    var sum: u64 = 0;
    var vit = visited.keyIterator();
    while (vit.next()) |v| {
        sum += v.*;
    }

    return std.fmt.bufPrint(&buf, "{d}", .{sum}) catch "error";
}
