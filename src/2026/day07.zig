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

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var name_to_id = std.StringHashMap(usize).init(gpa);
    defer name_to_id.deinit();
    var positions = std.AutoHashMap(usize, Position).init(gpa);
    defer positions.deinit();
    var locations = std.AutoHashMap(usize, Location).init(gpa);
    defer locations.deinit();

    var num_location: usize = 0;
    var lit = std.mem.splitScalar(u8, input, '\n');
    while (lit.next()) |line| {
        if (line.len == 0) continue;
        var wit = std.mem.splitScalar(u8, line, ' ');
        const name = wit.next().?;
        _ = wit.next(); // is
        const op = wit.next().?;
        var loc: Location = undefined;
        if (std.mem.eql(u8, op, "at")) {
            // position
            const pos = wit.next().?;
            var pit = std.mem.splitScalar(u8, pos, ',');
            const x = try std.fmt.parseInt(i32, pit.next().?, 10);
            const y = try std.fmt.parseInt(i32, pit.next().?, 10);
            loc = .{ .position = .{ .x = x, .y = y } };
        } else if (std.mem.eql(u8, op, "between")) {
            // between
            const uname = wit.next().?;
            _ = wit.next().?; // and
            const vname = wit.next().?;

            var u = name_to_id.get(uname);
            if (u == null) {
                u = num_location;
                try name_to_id.put(uname, num_location);
                num_location += 1;
            }
            var v = name_to_id.get(vname);
            if (v == null) {
                v = num_location;
                try name_to_id.put(vname, num_location);
                num_location += 1;
            }
            loc = .{ .between = .{ .u = u.?, .v = v.? } };
        } else {
            // relative
            var pit = std.mem.splitScalar(u8, op, ',');
            const dx = try std.fmt.parseInt(i32, pit.next().?, 10);
            const dy = try std.fmt.parseInt(i32, pit.next().?, 10);
            _ = wit.next(); // from
            const from_name = wit.next().?;
            var from = name_to_id.get(from_name);
            if (from == null) {
                from = num_location;
                try name_to_id.put(from_name, num_location);
                num_location += 1;
            }

            loc = .{ .relative = .{ .dx = dx, .dy = dy, .from = from.? } };
        }
        var i = name_to_id.get(name);
        if (i == null) {
            i = num_location;
            try name_to_id.put(name, num_location);
            num_location += 1;
        }
        try locations.put(i.?, loc);
    }

    const shovel_id = name_to_id.get("SHOVEL").?;
    const pos = try getPosOf(shovel_id, &positions, &locations);
    return std.fmt.bufPrint(&buf, "{d},{d}", .{ pos.x, pos.y }) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var name_to_id = std.StringHashMap(usize).init(gpa);
    defer name_to_id.deinit();
    var positions = std.AutoHashMap(usize, Position).init(gpa);
    defer positions.deinit();
    var locations = try std.ArrayList(Equation).initCapacity(gpa, max_equations);
    defer locations.deinit(gpa);

    var num_location: usize = 0;
    var lit = std.mem.splitScalar(u8, input, '\n');
    while (lit.next()) |line| {
        if (line.len == 0) continue;
        var wit = std.mem.splitScalar(u8, line, ' ');
        const name = wit.next().?;
        _ = wit.next(); // is
        const op = wit.next().?;
        var loc: Location = undefined;
        if (std.mem.eql(u8, op, "at")) {
            // position
            const pos = wit.next().?;
            var pit = std.mem.splitScalar(u8, pos, ',');
            const x = try std.fmt.parseInt(i32, pit.next().?, 10);
            const y = try std.fmt.parseInt(i32, pit.next().?, 10);
            loc = .{ .position = .{ .x = x, .y = y } };
        } else if (std.mem.eql(u8, op, "between")) {
            // between
            const uname = wit.next().?;
            _ = wit.next().?; // and
            const vname = wit.next().?;

            var u = name_to_id.get(uname);
            if (u == null) {
                u = num_location;
                try name_to_id.put(uname, num_location);
                num_location += 1;
            }
            var v = name_to_id.get(vname);
            if (v == null) {
                v = num_location;
                try name_to_id.put(vname, num_location);
                num_location += 1;
            }
            loc = .{ .between = .{ .u = u.?, .v = v.? } };
        } else {
            // relative
            var pit = std.mem.splitScalar(u8, op, ',');
            const dx = try std.fmt.parseInt(i32, pit.next().?, 10);
            const dy = try std.fmt.parseInt(i32, pit.next().?, 10);
            _ = wit.next(); // from
            const from_name = wit.next().?;
            var from = name_to_id.get(from_name);
            if (from == null) {
                from = num_location;
                try name_to_id.put(from_name, num_location);
                num_location += 1;
            }

            loc = .{ .relative = .{ .dx = dx, .dy = dy, .from = from.? } };
        }
        var i = name_to_id.get(name);
        if (i == null) {
            i = num_location;
            try name_to_id.put(name, num_location);
            num_location += 1;
        }
        try locations.append(gpa, .{ .id = i.?, .loc = loc });
    }

    if (num_location < 100) {
        return std.fmt.bufPrint(&buf, "No X in example", .{}) catch "error";
    }

    // For this part, I tried using the same approach as part1 but
    // system cannot be resolved, even by adding deduced locations (inverse relative,
    // and extrapolation (u-a-v, we can get v from u and a)).
    // So instead solve it as a linear system?

    const rows: usize = locations.items.len;
    const cols: usize = name_to_id.count();

    var ax = try gpa.alloc(f64, rows * cols);
    defer gpa.free(ax);
    var bx = try gpa.alloc(f64, rows);
    defer gpa.free(bx);
    const xx = try gpa.alloc(f64, cols);
    defer gpa.free(xx);

    var ay = try gpa.alloc(f64, rows * cols);
    defer gpa.free(ay);
    var by = try gpa.alloc(f64, rows);
    defer gpa.free(by);
    const xy = try gpa.alloc(f64, cols);
    defer gpa.free(xy);

    @memset(ax, 0);
    @memset(bx, 0);
    @memset(ay, 0);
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
                ay[i * cols + u] = 1;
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
                ay[i * cols + u] = 1;
                ay[i * cols + v] = -1;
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
                ay[i * cols + u] = 2;
                ay[i * cols + aa] = -1;
                ay[i * cols + bb] = -1;
                by[i] = 0;
            },
        }
    }

    try gauss.gaussianEliminationF64(rows, cols, ax, bx, xx);
    try gauss.gaussianEliminationF64(rows, cols, ay, by, xy);
    const x_id = name_to_id.get("X").?;

    return std.fmt.bufPrint(&buf, "{d},{d}", .{ xx[x_id], xy[x_id] }) catch "error";
}
