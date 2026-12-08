const std = @import("std");
const ArrayQueue = @import("lib").ds.queue.ArrayQueue;

var buf: [2048]u8 = undefined;
const max_button: usize = 9;

const Button = union(enum) {
    append: usize,
    mul: usize,
    div: usize,
    replace: struct { from: usize, to: usize },
    oct,
    bksp,

    pub fn apply(self: Button, value: usize) usize {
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
                if (value == 0) return if (r.from == 0) r.to else 0;
                var v = value;
                var res: usize = 0;
                var place: usize = 1;
                while (v > 0) : (v /= 10) {
                    var d = v % 10;
                    if (d == r.from) {
                        d = r.to;
                    }
                    res += d * place;
                    place *= 10;
                }
                return res;
            },
            .oct => {
                var v = value;
                var res: usize = 0;
                var place: usize = 1;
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
            '/' => .{ .div = try std.fmt.parseInt(usize, inner[1..], 10) },
            '*' => .{ .mul = try std.fmt.parseInt(usize, inner[1..], 10) },
            else => if (std.mem.indexOf(u8, inner, "->")) |arrow|
                .{ .replace = .{ .from = try std.fmt.parseUnsigned(usize, inner[0..1], 10), .to = try std.fmt.parseUnsigned(usize, inner[arrow + 2 .. arrow + 3], 10) } }
            else
                .{ .append = try std.fmt.parseInt(usize, inner, 10) },
        };

        buttons[num_buttons] = b;
        num_buttons += 1;
    }

    // BFS
    var q = try ArrayQueue(usize).initCapacity(gpa, 100);
    defer q.deinit();
    const max_nodes: usize = 1_000;
    var visited: [max_nodes]bool = @splat(false);
    var depths: [max_nodes]u8 = @splat(0);

    try q.enqueue(0);
    visited[0] = true;
    depths[0] = 0;
    while (!q.isEmpty()) {
        const v = q.dequeue() orelse continue;
        const depth = depths[v];
        if (depth >= 3) continue;
        for (buttons[0..num_buttons]) |btn| {
            const candidate = btn.apply(v);
            if (!visited[candidate]) {
                visited[candidate] = true;
                depths[candidate] = depth + 1;
                try q.enqueue(candidate);
            }
        }
    }

    var sum: usize = 0;
    for (0..max_nodes) |i| {
        if (visited[i])
            sum += i;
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
            '/' => .{ .div = try std.fmt.parseInt(usize, inner[1..], 10) },
            '*' => .{ .mul = try std.fmt.parseInt(usize, inner[1..], 10) },
            else => if (std.mem.indexOf(u8, inner, "->")) |arrow|
                .{ .replace = .{ .from = try std.fmt.parseUnsigned(usize, inner[0..1], 10), .to = try std.fmt.parseUnsigned(usize, inner[arrow + 2 .. arrow + 3], 10) } }
            else
                .{ .append = try std.fmt.parseInt(usize, inner, 10) },
        };

        buttons[num_buttons] = b;
        num_buttons += 1;
    }

    // BFS
    var q = try ArrayQueue(usize).initCapacity(gpa, 100);
    defer q.deinit();
    const max_nodes: usize = 10_000;
    var visited: [max_nodes]bool = @splat(false);

    try q.enqueue(0);
    visited[0] = true;
    while (!q.isEmpty()) {
        const v = q.dequeue() orelse continue;
        for (buttons[0..num_buttons]) |btn| {
            const candidate = btn.apply(v);
            if (candidate > 9999) continue;
            if (!visited[candidate]) {
                visited[candidate] = true;
                try q.enqueue(candidate);
            }
        }
    }

    var sum: usize = 0;
    for (0..max_nodes) |i| {
        if (visited[i])
            sum += i;
    }

    return std.fmt.bufPrint(&buf, "{d}", .{sum}) catch "error";
}
