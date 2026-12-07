const std = @import("std");
const lib = @import("lib");
const gauss = lib.math.gauss;

var buf: [2048]u8 = undefined;
const max_num_lights: usize = 10;
const max_num_machines: usize = 150;
const max_num_buttons: usize = 13;

const ProblemError = error{Unsolvable};

const max_states: usize = 1 << max_num_lights;
const ShiftType = u4;
const ButtonMaskShift = std.math.Log2Int(u32);
const INF: usize = std.math.maxInt(usize);

const ParityResult = struct {
    cost: usize,
    jolts: [max_num_lights]usize,
};

const Ctx = struct {
    lines: []const []const u8,
    results: []usize,
    allocator: std.mem.Allocator,
};

fn job(ctx: *Ctx, index: usize) void {
    const line = ctx.lines[index];
    const presses = solveLine(ctx, line) catch unreachable;
    ctx.results[index] = presses;
}

fn minPresses(target_mask: usize, buttons: []const u16, num_lights: usize) !usize {
    if (target_mask == 0) return 0;

    var visited: [max_states]bool = undefined;
    var dist: [max_states]u8 = undefined;
    var queue_state: [max_states]usize = undefined;

    const num_states: usize = @as(usize, 1) << @intCast(num_lights);

    for (0..num_states) |i| {
        visited[i] = false;
    }

    var head: usize = 0;
    var tail: usize = 0;

    queue_state[tail] = 0;
    tail += 1;
    visited[0] = true;
    dist[0] = 0;

    while (head < tail) {
        const cur = queue_state[head];
        head += 1;

        if (cur == target_mask) {
            return dist[cur];
        }

        const d = dist[cur];
        for (buttons) |b| {
            const next = cur ^ b;
            if (!visited[next]) {
                visited[next] = true;
                dist[next] = d + 1;
                queue_state[tail] = next;
                tail += 1;
            }
        }
    }

    return ProblemError.Unsolvable;
}

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    _ = gpa;
    var result: usize = 0;

    var it = std.mem.splitScalar(u8, input[0 .. input.len - 1], '\n');
    while (it.next()) |line| {
        var target: usize = 0;
        var num_lights: u4 = 0;
        var num_buttons: usize = 0;
        var buttons: [max_num_buttons]u16 = undefined;

        var parts = std.mem.splitScalar(u8, line, ' ');
        while (parts.next()) |part| {
            if (part[0] == '[') {
                for (part[1 .. part.len - 1]) |c| {
                    target <<= 1;
                    if (c == '#') {
                        target |= 1;
                    }
                    num_lights += 1;
                }
            }
            if (part[0] == '(') {
                var b_it = std.mem.splitScalar(u8, part[1 .. part.len - 1], ',');
                var b_value: u16 = 0;
                while (b_it.next()) |button| {
                    const bit_index = try std.fmt.parseInt(u4, button, 10);
                    b_value |= @as(u16, 1) << (num_lights - 1 - bit_index);
                }
                buttons[num_buttons] = b_value;
                num_buttons += 1;
            }
        }

        const N: usize = num_lights;
        const M: usize = num_buttons;

        const presses = try minPresses(target, buttons[0..M], N);
        result += presses;
    }

    return std.fmt.bufPrint(&buf, "{d}", .{result}) catch "error";
}

fn solveLine(ctx: *Ctx, line: []const u8) !usize {
    var target_joltage: [max_num_lights]usize = @splat(0);
    var num_lights: u16 = 0;
    var num_buttons: u16 = 0;
    var buttons: [max_num_buttons]u16 = undefined;

    var parts = std.mem.splitScalar(u8, line, ' ');
    while (parts.next()) |part| {
        if (part[0] == '(') {
            var b_it = std.mem.splitScalar(u8, part[1 .. part.len - 1], ',');
            var b_value: u16 = 0;
            while (b_it.next()) |button| {
                const bit_index = try std.fmt.parseInt(u4, button, 10);
                const shift = @as(ShiftType, @intCast(bit_index));
                b_value |= @as(u16, 1) << shift;
            }
            buttons[num_buttons] = b_value;
            num_buttons += 1;
        }
        if (part[0] == '{') {
            var t_it = std.mem.splitScalar(u8, part[1 .. part.len - 1], ',');
            var jolt_index: u16 = 0;
            while (t_it.next()) |light| {
                const target_jolts = try std.fmt.parseInt(usize, light, 10);
                target_joltage[jolt_index] = target_jolts;
                jolt_index += 1;
            }
            num_lights = jolt_index;
        }
    }

    std.debug.assert(num_lights <= max_num_lights);
    std.debug.assert(num_buttons <= max_num_buttons);

    // For part 1, it was only to find a combination of button presses s.t. the parity matched
    // This is an hint to reuse this concept here for part 2
    // Let y = {3, 5, 4, 7}, the required jolts for each light
    // We can define b = p + 2*b'
    //  where
    //      p  = b mod 2
    //      b' = floor(b / 2)
    // If A is a matrix s.t. A[i, j] = 1 if button i is connected to light j, 0 otherwise
    // A is num light by num buttons
    // So Ab = y
    //    A(p + 2b') = y
    //    Ap + 2Ab' = y => Ap = y (mod 2)
    // We can rearrange
    //    Ap + 2Ab' = y
    //    Ab' = (y - Ap) / 2
    // Because Ap = y (mod 2), division by 2 results in an integer
    // A is positive definite, b' >= 0, so we have a solution if Ap <= y (to avoid negative y - Ap)
    // Soving for b' is equivalent to b since p is "constant"
    //
    // Let's consider this example
    //      [.##.] (3) (1,3) (2) (2,3) (0,2) (0,1) {3,5,4,7}
    // y0 = [3, 5, 4, 7]
    // p  = [1, 1, 0, 1]
    // Find all p0 in {0, 1} ^ num_buttons s.t. Ap0 has parity p
    // Example with buttons {b0, b1, b3, b4} ((3), ((1, 3), (2, 3), (0, 2))
    //  p0 = [1, 1, 0, 1, 1, 0] (cost of 4 presses)
    //  Ap0 = [1, 1, 2, 3] <= [3, 5, 4, 7]
    //  y1 = ([3, 5, 4, 7] - [1, 1, 2, 3]) / 2 = [1, 2, 1, 2]
    //  repeat...
    //  p1 = [0, 0, 0, 0, 1, 0] (cost of 1 press)
    //  y2 = [0, 1, 0, 1]
    //  p2 = [0, 1, 0, 0, 0, 0] (cost of 1 press)
    //  y3 = [0, 0, 0, 0] (cost of 0 press)
    //  Total cost = |p0| + 2 (|p1| + 2 (|p2| + 2 * 0)) = 10

    // buttons already contains a binary mask of what light each button is connected to
    // Build a map of parity -> {min button presses, jolts}
    const allocator = ctx.allocator;
    var min_presses = std.AutoHashMap(u16, ParityResult).init(allocator);
    defer min_presses.deinit();

    for (0..try std.math.powi(u16, 2, num_buttons)) |btns| {
        var parity: u16 = 0;
        for (0..num_buttons) |bi| {
            const pos: u4 = @intCast(bi);
            if (btns & (@as(u16, 1) << pos) != 0) {
                parity ^= buttons[bi];
            }
        }
        const cost = @popCount(btns);
        const entry = try min_presses.getOrPutValue(parity, .{ .cost = std.math.maxInt(u16), .jolts = @splat(0) });
        if (cost < entry.value_ptr.*.cost) {
            var jolts: [max_num_lights]usize = @splat(0);
            for (0..num_lights) |li| {
                const pos: u4 = @intCast(li);
                if (btns & (@as(u16, 1) << pos) != 0) {
                    jolts[li] += 1;
                }
            }
            entry.value_ptr.*.cost = cost;
            entry.value_ptr.*.jolts = jolts;
        }
    }

    return min_cost(&min_presses, target_joltage, num_lights);
}

fn min_cost(min_presses: *std.AutoHashMap(u16, ParityResult), y0: [max_num_lights]usize, num_lights: usize) !usize {
    // Let's consider this example
    //      [.##.] (3) (1,3) (2) (2,3) (0,2) (0,1) {3,5,4,7}
    // y0 = [3, 5, 4, 7]
    // p  = [1, 1, 0, 1]
    // Find all p0 in {0, 1} ^ num_buttons s.t. Ap0 has parity p
    // Example with buttons {b0, b1, b3, b4} ((3), ((1, 3), (2, 3), (0, 2))
    //  p0 = [1, 1, 0, 1, 1, 0] (cost of 4 presses)
    //  Ap0 = [1, 1, 2, 3] <= [3, 5, 4, 7]
    //  y1 = ([3, 5, 4, 7] - [1, 1, 2, 3]) / 2 = [1, 2, 1, 2]
    //  repeat...
    //  p1 = [0, 0, 0, 0, 1, 0] (cost of 1 press)
    //  y2 = [0, 1, 0, 1]
    //  p2 = [0, 1, 0, 0, 0, 0] (cost of 1 press)
    //  y3 = [0, 0, 0, 0] (cost of 0 press)
    //  Total cost = |p0| + 2 (|p1| + 2 (|p2| + 2 * 0)) = 10
    var all_zeroes: bool = true;
    for (0..num_lights) |i| {
        if (y0[i] > 0) {
            all_zeroes = false;
        }
    }
    if (all_zeroes) {
        return 0;
    }

    var p0: u16 = 0;
    for (0..num_lights) |i| {
        const ii: u4 = @intCast(i);
        p0 |= (@as(u16, @intCast(y0[i] % 2)) << ii);
    }
    const entry = min_presses.get(p0).?;
    const cost = entry.cost;
    const ap0 = entry.jolts;
    var y1: [max_num_lights]usize = @splat(0);
    for (0..num_lights) |i| {
        if (ap0[i] > y0[i])
            return error.NotSolvable;
        std.debug.print("y0({d}) = {d}\n", .{ i, y0[i] });
        y1[i] = (y0[i] - ap0[i]) / 2;
    }

    return cost + 2 * try min_cost(min_presses, y1, num_lights);
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var lines = try std.ArrayList([]const u8).initCapacity(gpa, max_num_machines);
    defer lines.deinit(gpa);

    var it = std.mem.splitScalar(u8, input[0 .. input.len - 1], '\n');
    while (it.next()) |line| {
        try lines.append(gpa, line);
    }

    const line_slice = lines.items;

    var results = try gpa.alloc(usize, line_slice.len);
    defer gpa.free(results);

    //     const IoPool = lib.io_pool.IoPool;
    //
    var ctx = Ctx{
        .lines = line_slice,
        .results = results[0..],
        .allocator = gpa,
    };
    const r = try solveLine(&ctx, lines.items[0]);
    std.debug.print("{d}\n", .{r});

    //     const Pool = IoPool(Ctx, job);
    //     var pool = Pool.init(io, &ctx, line_slice.len);
    //     try pool.run();
    //
    var total: usize = 0;
    total += 1;
    //     for (results) |r| total += r;

    return std.fmt.bufPrint(&buf, "{d}", .{total}) catch "error";
}
