const std = @import("std");
const lib = @import("lib");
const min_heap = lib.ds.min_heap;
const DSU = lib.ds.dsu.DSU(u16);

var buf: [2048]u8 = undefined;

const Point = struct {
    x: i32,
    y: i32,
    z: i32,
};
const size: usize = 1000;
const ConnMinHeap = min_heap.MinHeap(Connection, connectionComparator);
const ConnMaxHeap = min_heap.MinHeap(Connection, connectionMaxComparator);

pub fn pointDistance(p1: Point, p2: Point) u64 {
    const dx = @as(i64, p1.x) - p2.x;
    const dy = @as(i64, p1.y) - p2.y;
    const dz = @as(i64, p1.z) - p2.z;
    return @intCast(dx * dx + dy * dy + dz * dz);
}

const Connection = struct {
    from: u16,
    to: u16,
    distance: u64,
};

fn connectionComparator(context: void, a: Connection, b: Connection) bool {
    _ = context;
    return a.distance < b.distance;
}

fn connectionMaxComparator(context: void, a: Connection, b: Connection) bool {
    _ = context;
    return a.distance > b.distance;
}

fn parsePoints(points: *[size]Point, input: []const u8) !usize {
    var numPoints: usize = 0;
    var it = std.mem.splitScalar(u8, input, '\n');
    while (it.next()) |line| {
        var parts = std.mem.splitScalar(u8, line, ',');
        if (parts.next()) |x| {
            if (parts.next()) |y| {
                if (parts.next()) |z| {
                    const zz = std.mem.trim(u8, z, " \n");
                    if (numPoints == size) return error.TooManyPoints;
                    points[numPoints] = Point{
                        .x = try std.fmt.parseInt(i32, x, 10),
                        .y = try std.fmt.parseInt(i32, y, 10),
                        .z = try std.fmt.parseInt(i32, zz, 10),
                    };
                    numPoints += 1;
                }
            }
        }
    }
    return numPoints;
}

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var points: [size]Point = undefined;
    const numPoints = try parsePoints(&points, input);
    const maxConnections: usize = if (numPoints > 100) 1000 else 10;

    var heap = try ConnMaxHeap.initCapacity(gpa, {}, maxConnections);
    defer heap.deinit();

    for (0..numPoints) |i| {
        for (i + 1..numPoints) |j| {
            const dist = pointDistance(points[i], points[j]);
            const conn = Connection{ .from = @intCast(i), .to = @intCast(j), .distance = dist };
            // Only keep `maxConnections` entries
            if (heap.len() < maxConnections) {
                try heap.push(conn);
            } else if (dist < heap.peek().?.distance) {
                _ = heap.replaceRoot(conn);
            }
        }
    }

    var circuit: [size]u16 = @splat(0);
    var numCircuits: u16 = 0;
    for (heap.items.items) |conn| {
        const c1 = circuit[conn.from];
        const c2 = circuit[conn.to];

        if (c1 == 0 and c2 == 0) {
            // New circuit
            numCircuits += 1;
            circuit[conn.from] = numCircuits;
            circuit[conn.to] = numCircuits;
        } else if (c1 == 0) {
            // Merge with second circuit
            circuit[conn.from] = c2;
        } else if (c2 == 0) {
            // Merge with first circuit
            circuit[conn.to] = c1;
        } else if (c1 == c2) {
            // Already in same circuit
        } else {
            // Merge circuits - rename higher circuit to lower circuit
            const keepCircuit = @min(c1, c2);
            const removeCircuit = @max(c1, c2);
            for (0..numPoints) |i| {
                if (circuit[i] == removeCircuit) {
                    circuit[i] = keepCircuit;
                }
            }
        }
    }

    var map = std.AutoHashMap(usize, usize).init(gpa);
    defer map.deinit();
    for (0..numPoints) |i| {
        if (circuit[i] == 0) {
            try map.put(size + i, 1);
            continue;
        }
        const entry = try map.getOrPut(circuit[i]);
        if (!entry.found_existing) {
            entry.value_ptr.* = 1;
        } else {
            entry.value_ptr.* += 1;
        }
    }

    var counts = try std.ArrayList(usize).initCapacity(gpa, 100);
    defer counts.deinit(gpa);

    var vit = map.valueIterator();
    while (vit.next()) |value| {
        try counts.append(gpa, value.*);
    }

    std.mem.sort(usize, counts.items, {}, comptime std.sort.desc(usize));

    const top1 = if (counts.items.len > 0) counts.items[0] else 0;
    const top2 = if (counts.items.len > 1) counts.items[1] else 0;
    const top3 = if (counts.items.len > 2) counts.items[2] else 0;

    return std.fmt.bufPrint(&buf, "{d}", .{top1 * top2 * top3}) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var points: [size]Point = undefined;
    const numPoints = try parsePoints(&points, input);

    var heap = try ConnMinHeap.initCapacity(gpa, {}, numPoints * (numPoints - 1) / 2);
    defer heap.deinit();
    for (0..numPoints) |i| {
        for (i + 1..numPoints) |j| {
            const dist = pointDistance(points[i], points[j]);
            try heap.push(.{ .from = @intCast(i), .to = @intCast(j), .distance = dist });
        }
    }

    var circuits = try DSU.init(gpa, numPoints);
    defer circuits.deinit();
    while (heap.pop()) |edge| {
        if (!circuits.conj(edge.from, edge.to)) continue;
        if (circuits.numSets() == 1) {
            const product = @as(i64, points[edge.from].x) * points[edge.to].x;
            return try std.fmt.bufPrint(&buf, "{d}", .{product});
        }
    }
    return error.NotEnoughPoints;
}
