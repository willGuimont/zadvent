const std = @import("std");
const adjacency = @import("lib").graph.adjacency;
const multidim_array = @import("lib").ds.multidim_array;

var buf: [2048]u8 = undefined;
const max_nodes = 2027;

const Coord = struct {
    x: i32,
    y: i32,

    fn add(self: Coord, other: Coord) Coord {
        return .{
            .x = self.x + other.x,
            .y = self.y + other.y,
        };
    }

    fn sub(self: Coord, other: Coord) Coord {
        return .{
            .x = self.x - other.x,
            .y = self.y - other.y,
        };
    }

    pub fn eql(self: Coord, other: Coord) bool {
        return self.x == other.x and self.y == other.y;
    }
};
const light_coords = [_]Coord{
    .{ .x = 47, .y = 30 }, // ID 1
    .{ .x = 29, .y = 59 }, // ID 2
    .{ .x = 56, .y = 35 }, // ID 3
};
const light_coords_example = [_]Coord{
    .{ .x = 11, .y = 20 }, // ID 1
    .{ .x = 10, .y = 22 }, // ID 2
    .{ .x = 12, .y = 20 }, // ID 3
};
const target_light: usize = 2026;
const target_light_example: usize = 7;
const square_size: i32 = 41;
const square_size_example: i32 = 3;

const DistFrom = struct {
    const Self = @This();
    dist: []?usize,

    fn visit(self: *Self, node: usize, depth: usize) adjacency.Action {
        self.dist[node] = depth;
        return .@"continue";
    }
};

fn distanceFrom(allocator: std.mem.Allocator, graph: adjacency.AdjacencyList(u1), start: usize) ![]?usize {
    const dist = try allocator.alloc(?usize, graph.size());
    errdefer allocator.free(dist);

    @memset(dist, null);

    var recorder = DistFrom{ .dist = dist };
    try graph.bfs(allocator, start, &recorder, DistFrom.visit);
    return dist;
}

fn computePos(a: i32, b: i32, size: i32) Coord {
    const y = @divTrunc(a + b - (size - 1), 2);
    const x = a - y;
    return .{ .x = x, .y = y };
}

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var graph = try adjacency.AdjacencyList(u1).init(gpa, max_nodes);
    defer graph.deinit();

    var nodes = std.AutoHashMap(usize, void).init(gpa);
    defer nodes.deinit();

    var iit = std.mem.splitScalar(u8, input, '\n');
    while (iit.next()) |line| {
        if (line.len == 0) continue;
        var lit = std.mem.splitScalar(u8, line, '-');
        const from = try std.fmt.parseInt(usize, lit.first(), 10);
        try nodes.put(from, {});

        const rest = lit.rest();
        var to_it = std.mem.splitScalar(u8, rest, ',');
        while (to_it.next()) |tostr| {
            const to = try std.fmt.parseInt(usize, tostr, 10);
            try nodes.put(to, {});
            try graph.addUndirectedEdge(from, to, 1);
        }
    }

    // Remove outer until only one node remains
    var to_remove = std.AutoHashMap(usize, void).init(gpa);
    defer to_remove.deinit();
    var nbrs: std.ArrayList(usize) = .empty;
    defer nbrs.deinit(gpa);
    while (nodes.count() > 1) {
        to_remove.clearRetainingCapacity();
        var kit = nodes.keyIterator();
        while (kit.next()) |i| {
            // Corners have deg 2, sides deg 3
            if (graph.degree(i.*) <= 3) {
                try to_remove.put(i.*, {});
            }
        }
        var rit = to_remove.keyIterator();
        while (rit.next()) |i| {
            _ = nodes.remove(i.*);
            nbrs.clearRetainingCapacity();
            var nit = graph.neighbors(i.*);
            while (nit.next()) |e| try nbrs.append(gpa, e.key_ptr.*);
            for (nbrs.items) |j| _ = graph.removeUndirectedEdge(i.*, j);
        }
    }

    var res = nodes.keyIterator();
    return std.fmt.bufPrint(&buf, "{d}", .{res.next().?.*}) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var graph = try adjacency.AdjacencyList(u1).init(gpa, max_nodes);
    defer graph.deinit();

    var nodes = std.AutoHashMap(usize, void).init(gpa);
    defer nodes.deinit();

    var iit = std.mem.splitScalar(u8, input, '\n');
    while (iit.next()) |line| {
        if (line.len == 0) continue;
        var lit = std.mem.splitScalar(u8, line, '-');
        const from = try std.fmt.parseInt(usize, lit.first(), 10);
        try nodes.put(from, {});

        const rest = lit.rest();
        var to_it = std.mem.splitScalar(u8, rest, ',');
        while (to_it.next()) |tostr| {
            const to = try std.fmt.parseInt(usize, tostr, 10);
            try nodes.put(to, {});
            try graph.addUndirectedEdge(from, to, 1);
        }
    }

    // Crazy idea, instead of trying to build the full grid with all relative positions
    // For the given example:
    // 4--9--2
    // |  |  |
    // 1--6--5
    // |  |  |
    // 3--8--7
    // Build another coordinate system based on the distance from two consecutive corners
    // Here, noted [dist from A | dist from B], can be done easily with floyd-warshall + matrix lookup (or better a bfs)
    // A               B
    // [0|2] [1|1] [2|0]
    // [1|3] [2|2] [3|1]
    // [2|4] [3|3] [4|2]
    // Then, we associate
    // ID 1: [1|3] to (11, 20)
    // ID 2: [2|0] to (10, 22)
    // ID 3: [2|4] to (12, 20)
    // But [A|B] coordinate is a bit awkward, so we can project to a (x, y) coords
    // We know that A = x + y           (manhattan distance from top left)
    //              B = (N - 1 - x) + y (manhattan distance from top right)
    // Summing both equations
    //              A + B = x + y + (N - 1 - x) + y
    //                    = 2y + (N - 1)
    //                  y = (A + B - (N - 1)) / 2
    //                  x = A - y
    // We can check if corners A and B were chosen correctly (8 possibilities = 4 choices for A * 2 choices for B)
    // by using dx and dy

    const is_real = nodes.count() > 100;
    const size = if (is_real) square_size else square_size_example;
    const light_pos = if (is_real) light_coords else light_coords_example;
    const target = if (is_real) target_light else target_light_example;

    const expected_d12 = light_pos[1].sub(light_pos[0]);
    const expected_d23 = light_pos[2].sub(light_pos[1]);
    const expected_d13 = light_pos[2].sub(light_pos[0]);

    var corners: [4]usize = undefined;
    var corner_i: usize = 0;
    var nit = nodes.keyIterator();
    while (nit.next()) |n| {
        const i = n.*;
        if (graph.degree(i) == 2) {
            corners[corner_i] = i;
            corner_i += 1;
        }
    }

    // Precompute distances from all corners
    var distances: [4][]?usize = undefined;
    for (corners, 0..) |corner, idx| {
        distances[idx] = try distanceFrom(gpa, graph, corner);
    }
    defer for (distances) |d| gpa.free(d);

    var result: Coord = undefined;
    all_corners: for (0..4) |i| {
        for (0..4) |j| {
            if (i == j) continue;
            if (distances[i][corners[j]].? != @as(usize, @intCast(size - 1))) continue;
            const dist_a = distances[i];
            const dist_b = distances[j];

            // Get pos of id 1, 2 and 3
            const a1 = dist_a[1].?;
            const b1 = dist_b[1].?;
            const a2 = dist_a[2].?;
            const b2 = dist_b[2].?;
            const a3 = dist_a[3].?;
            const b3 = dist_b[3].?;

            const p1 = computePos(@intCast(a1), @intCast(b1), size);
            const p2 = computePos(@intCast(a2), @intCast(b2), size);
            const p3 = computePos(@intCast(a3), @intCast(b3), size);
            const d12 = p2.sub(p1);
            const d23 = p3.sub(p2);
            const d13 = p3.sub(p1);

            if (expected_d12.eql(d12) and expected_d23.eql(d23) and expected_d13.eql(d13)) {
                const offset = light_pos[0].sub(p1);
                const a = dist_a[target].?;
                const b = dist_b[target].?;
                const p = computePos(@intCast(a), @intCast(b), size);
                result = p.add(offset);
                break :all_corners;
            }
        }
    }

    return std.fmt.bufPrint(&buf, "{d},{d}", .{ result.x, result.y }) catch "error";
}
