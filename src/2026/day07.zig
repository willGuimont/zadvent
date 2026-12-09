const std = @import("std");
const gauss = @import("lib").math.gauss;

var buf: [2048]u8 = undefined;

const Location = union(enum) {
    position: struct { x: i32, y: i32 },
    relative: struct { dx: i32, dy: i32, from: usize },
    between: struct { u: usize, v: usize },
};
const Position = struct {
    x: i32,
    y: i32,
};
const max_equations: usize = 10000;
const Equation = struct {
    id: usize,
    loc: Location,
};

fn getPosOf(i: usize, positions: *std.AutoHashMap(usize, Position), locations: *std.AutoHashMap(usize, Location)) !Position {
    const pos = positions.get(i);
    if (pos) |p| {
        return p;
    }

    const loc = locations.get(i).?;
    const p: Position = switch (loc) {
        .position => |p| .{ .x = p.x, .y = p.y },
        .relative => |p| blk: {
            const from = try getPosOf(p.from, positions, locations);
            break :blk .{ .x = from.x + p.dx, .y = from.y + p.dy };
        },
        .between => |p| blk: {
            const u = try getPosOf(p.u, positions, locations);
            const v = try getPosOf(p.v, positions, locations);
            break :blk .{ .x = @divTrunc(u.x + v.x, 2), .y = @divTrunc(u.y + v.y, 2) };
        },
    };
    try positions.put(i, p);
    return p;
}

fn getOrAddId(name_to_id: *std.StringHashMap(usize), name: []const u8) !usize {
    const entry = try name_to_id.getOrPut(name);
    if (!entry.found_existing) {
        entry.value_ptr.* = name_to_id.count() - 1;
    }
    return entry.value_ptr.*;
}

fn parseEquations(gpa: std.mem.Allocator, input: []const u8, name_to_id: *std.StringHashMap(usize)) !std.ArrayList(Equation) {
    var equations = try std.ArrayList(Equation).initCapacity(gpa, max_equations);
    errdefer equations.deinit(gpa);

    var lit = std.mem.splitScalar(u8, input, '\n');
    while (lit.next()) |line| {
        if (line.len == 0) continue;
        var wit = std.mem.splitScalar(u8, line, ' ');
        const name = wit.next().?;
        _ = wit.next(); // is
        const op = wit.next().?;
        const loc: Location = if (std.mem.eql(u8, op, "at")) blk: {
            const pos = wit.next().?;
            var pit = std.mem.splitScalar(u8, pos, ',');
            const x = try std.fmt.parseInt(i32, pit.next().?, 10);
            const y = try std.fmt.parseInt(i32, pit.next().?, 10);
            break :blk .{ .position = .{ .x = x, .y = y } };
        } else if (std.mem.eql(u8, op, "between")) blk: {
            const uname = wit.next().?;
            _ = wit.next().?; // and
            const vname = wit.next().?;
            const u = try getOrAddId(name_to_id, uname);
            const v = try getOrAddId(name_to_id, vname);
            break :blk .{ .between = .{ .u = u, .v = v } };
        } else blk: {
            var pit = std.mem.splitScalar(u8, op, ',');
            const dx = try std.fmt.parseInt(i32, pit.next().?, 10);
            const dy = try std.fmt.parseInt(i32, pit.next().?, 10);
            _ = wit.next(); // from
            const from_name = wit.next().?;
            const from = try getOrAddId(name_to_id, from_name);
            break :blk .{ .relative = .{ .dx = dx, .dy = dy, .from = from } };
        };
        const id = try getOrAddId(name_to_id, name);
        try equations.append(gpa, .{ .id = id, .loc = loc });
    }

    return equations;
}

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const alloc = arena.allocator();

    var name_to_id = std.StringHashMap(usize).init(alloc);
    const equations = try parseEquations(alloc, input, &name_to_id);

    var positions = std.AutoHashMap(usize, Position).init(alloc);
    var locations = std.AutoHashMap(usize, Location).init(alloc);
    for (equations.items) |eq| {
        try locations.put(eq.id, eq.loc);
    }

    const shovel_id = name_to_id.get("SHOVEL").?;
    const pos = try getPosOf(shovel_id, &positions, &locations);
    return std.fmt.bufPrint(&buf, "{d},{d}", .{ pos.x, pos.y }) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const alloc = arena.allocator();

    var name_to_id = std.StringHashMap(usize).init(alloc);
    const locations = try parseEquations(alloc, input, &name_to_id);

    if (name_to_id.count() < 100) {
        return std.fmt.bufPrint(&buf, "No X in example", .{}) catch "error";
    }

    // For this part, I tried using the same approach as part1 but
    // system cannot be resolved, even by adding deduced locations (inverse relative,
    // and extrapolation (u-a-v, we can get v from u and a)).
    // So instead solve it as a linear system?

    const rows: usize = locations.items.len;
    const cols: usize = name_to_id.count();

    const ax = try alloc.alloc(f64, rows * cols);
    const bx = try alloc.alloc(f64, rows);
    const xx = try alloc.alloc(f64, cols);
    const by = try alloc.alloc(f64, rows);
    const xy = try alloc.alloc(f64, cols);

    @memset(ax, 0);
    @memset(bx, 0);
    @memset(by, 0);

    for (locations.items, 0..) |eq, i| {
        const u = eq.id;
        const loc = eq.loc;
        switch (loc) {
            .position => |p| {
                // u is at p
                // x
                ax[i * cols + u] = 1;
                bx[i] = p.x;
                // y
                by[i] = p.y;
            },
            .relative => |p| {
                // u is at v + delta
                // u = v + delta
                // delta = u - v
                // x
                const v = p.from;
                ax[i * cols + u] = 1;
                ax[i * cols + v] = -1;
                bx[i] = p.dx;
                // y
                by[i] = p.dy;
            },
            .between => |p| {
                // u is between (a, b)
                // u = (a + b) / 2
                // 2u = a + b
                // 2u - a - b = 0
                // x
                const aa = p.u;
                const bb = p.v;
                ax[i * cols + u] = 2;
                ax[i * cols + aa] = -1;
                ax[i * cols + bb] = -1;
                bx[i] = 0;
                // y
                by[i] = 0;
            },
        }
    }

    try gauss.gaussianEliminationF64Multi(2, rows, cols, ax, .{ bx, by }, .{ xx, xy });
    const x_id = name_to_id.get("X").?;

    return std.fmt.bufPrint(&buf, "{d},{d}", .{ xx[x_id], xy[x_id] }) catch "error";
}
