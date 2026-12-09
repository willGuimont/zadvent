const std = @import("std");
const Allocator = std.mem.Allocator;
const graph = @import("core.zig");

pub const Edge = graph.Edge;
pub const DSU = @import("../ds/dsu.zig").DSU;

/// Compare two edges by weight for ascending sort.
pub fn compareEdges(context: void, a: Edge, b: Edge) bool {
    _ = context;
    return a.weight < b.weight;
}

/// Build a minimum spanning tree from `vertices` using Kruskal's algorithm and
/// return the selected edges in ascending weight order.
pub fn kruskal(comptime V: type, allocator: Allocator, vertices: []const V, weight_fn: fn (V, V) f32) !std.ArrayList(Edge) {
    const num_vertices = vertices.len;

    // Generate all unique undirected edges.
    var all_edges = try std.ArrayList(Edge).initCapacity(allocator, num_vertices * (num_vertices - 1) / 2);
    errdefer all_edges.deinit(allocator);

    for (0..num_vertices) |i| {
        for (i + 1..num_vertices) |j| {
            const weight = weight_fn(vertices[i], vertices[j]);
            try all_edges.append(allocator, Edge{ .u = i, .v = j, .weight = weight });
        }
    }

    // Sort edges so we can greedily pick the lightest non-cycling ones.
    std.mem.sort(Edge, all_edges.items, {}, compareEdges);

    // Collect edges that end up in the MST.
    var mst_edges = try std.ArrayList(Edge).initCapacity(allocator, num_vertices - 1);
    errdefer mst_edges.deinit(allocator);

    var dsu = try DSU(usize).init(allocator, num_vertices);
    defer dsu.deinit();

    var edges_count: usize = 0;
    const max_edges = num_vertices - 1;

    for (all_edges.items) |edge| {
        if (edges_count == max_edges) {
            break;
        }

        // Add edge if it connects two different components.
        if (dsu.conj(edge.u, edge.v)) {
            try mst_edges.append(allocator, edge);
            edges_count += 1;
        }
    }

    all_edges.deinit(allocator);
    return mst_edges;
}

// Unit tests
test "Kruskal simple MST" {
    const allocator = std.testing.allocator;

    const Point = struct {
        x: i32,
        y: i32,
    };

    const dist = struct {
        fn f(a: Point, b: Point) f32 {
            const dx = @as(f32, @floatFromInt(a.x - b.x));
            const dy = @as(f32, @floatFromInt(a.y - b.y));
            return std.math.sqrt(dx * dx + dy * dy);
        }
    }.f;

    var verts = [_]Point{
        .{ .x = 0, .y = 0 },
        .{ .x = 1, .y = 0 },
        .{ .x = 2, .y = 0 },
    };

    var mst = try kruskal(Point, allocator, &verts, dist);
    defer mst.deinit(allocator);

    try std.testing.expectEqual(mst.items.len, 2);

    var total: f32 = 0;
    for (mst.items) |e| total += e.weight;
    try std.testing.expectApproxEqAbs(total, 2.0, 0.0001);
}
