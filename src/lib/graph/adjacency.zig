const std = @import("std");
const ArrayQueue = @import("../ds/queue.zig").ArrayQueue;
pub const Action = @import("core.zig").Action;

const root = @This();

/// Information passed to `visitFn` during a graph traversal.
pub const Visit = struct {
    node: usize,
    from: ?usize,
    depth: usize,
};

/// Weighted directed graph stored as an adjacency list.
///
/// Each node `0..size` owns a hash map of `neighbor -> weight`, so adding,
/// removing and looking up an edge is O(1) on average and iterating a
/// node's neighbors is O(degree). Adding an edge that already exists
/// overwrites its weight.
///
/// Example:
///   var graph = try AdjacencyList(u32).init(allocator, 4);
///   defer graph.deinit();
///   try graph.addEdge(0, 1, 5);
///   var it = graph.neighbors(0);
///   while (it.next()) |entry| { _ = entry.key_ptr.*; _ = entry.value_ptr.*; }
pub fn AdjacencyList(comptime Weight: type) type {
    return struct {
        const Self = @This();
        pub const Index = usize;
        pub const Visit = root.Visit;
        pub const Neighbors = std.AutoHashMapUnmanaged(Index, Weight);
        pub const Iterator = Neighbors.Iterator;

        nodes: []Neighbors,
        allocator: std.mem.Allocator,

        /// Create a graph with `node_count` nodes and no edges.
        pub fn init(allocator: std.mem.Allocator, node_count: usize) !Self {
            const nodes = try allocator.alloc(Neighbors, node_count);
            @memset(nodes, .empty);
            return .{ .nodes = nodes, .allocator = allocator };
        }

        pub fn deinit(self: *Self) void {
            for (self.nodes) |*n| n.deinit(self.allocator);
            self.allocator.free(self.nodes);
            self.* = undefined;
        }

        pub fn size(self: Self) usize {
            return self.nodes.len;
        }

        pub fn addEdge(self: *Self, from: Index, to: Index, weight: Weight) !void {
            std.debug.assert(to < self.nodes.len);
            try self.nodes[from].put(self.allocator, to, weight);
        }

        pub fn addUndirectedEdge(self: *Self, u: Index, v: Index, weight: Weight) !void {
            try self.addEdge(u, v, weight);
            try self.addEdge(v, u, weight);
        }

        /// Remove the directed edge `from -> to`. Returns whether it existed.
        pub fn removeEdge(self: *Self, from: Index, to: Index) bool {
            return self.nodes[from].remove(to);
        }

        /// Remove both directions of an edge between `u` and `v`.
        /// Returns whether either direction existed.
        pub fn removeUndirectedEdge(self: *Self, u: Index, v: Index) bool {
            const uv = self.removeEdge(u, v);
            const vu = self.removeEdge(v, u);
            return uv or vu;
        }

        pub fn hasEdge(self: Self, from: Index, to: Index) bool {
            return self.nodes[from].contains(to);
        }

        pub fn getWeight(self: Self, from: Index, to: Index) ?Weight {
            return self.nodes[from].get(to);
        }

        pub fn degree(self: Self, node: Index) usize {
            return self.nodes[node].count();
        }

        /// Iterate the outgoing edges of `node` as `key_ptr` (neighbor) /
        /// `value_ptr` (weight) entries. Invalidated by mutating `node`'s edges.
        pub fn neighbors(self: Self, node: Index) Iterator {
            return self.nodes[node].iterator();
        }

        /// Breadth-first traversal from `start`, ignoring edge weights.
        ///
        /// Calls `visitFn(context, visit)` once per reachable node in BFS
        /// order, where `visit.from` is the predecessor (`null` for `start`)
        /// and `visit.depth` is the number of edges from `start`.
        /// The returned `Action` controls the traversal.
        /// Pass a pointer as `context` to keep state across visits.
        pub fn bfs(
            self: Self,
            gpa: std.mem.Allocator,
            start: Index,
            context: anytype,
            comptime visitFn: fn (@TypeOf(context), visit: Self.Visit) Action,
        ) !void {
            const visited = try gpa.alloc(bool, self.nodes.len);
            defer gpa.free(visited);
            @memset(visited, false);

            var queue = try ArrayQueue(Self.Visit).initCapacity(gpa, self.nodes.len);
            defer queue.deinit();

            visited[start] = true;
            try queue.enqueue(.{ .node = start, .from = null, .depth = 0 });

            while (queue.dequeue()) |item| {
                switch (visitFn(context, item)) {
                    .stop => return,
                    .skip => continue,
                    .@"continue" => {},
                }
                var it = self.nodes[item.node].keyIterator();
                while (it.next()) |next| {
                    if (visited[next.*]) continue;
                    visited[next.*] = true;
                    try queue.enqueue(.{ .node = next.*, .from = item.node, .depth = item.depth + 1 });
                }
            }
        }
    };
}

/// Weighted directed graph stored as an adjacency list backed by `ArrayList`s.
///
/// Compared to `AdjacencyList`, each node stores a compact contiguous slice of
/// outgoing edges instead of a hash map: much lower memory/allocation overhead
/// and faster neighbor iteration (`[]const Edge`), at the cost of O(degree)
/// edge lookup and deletion. `addEdge` appends in O(1) without checking for
/// duplicate edges (use `setEdge` to overwrite if already present).
///
/// Example:
///   var graph = try ArrayAdjacencyList(u32).init(allocator, 4);
///   defer graph.deinit();
///   try graph.addEdge(0, 1, 5);
///   for (graph.neighbors(0)) |edge| { _ = edge.to; _ = edge.weight; }
pub fn ArrayAdjacencyList(comptime Weight: type) type {
    return struct {
        const Self = @This();
        pub const Index = usize;
        pub const Visit = root.Visit;
        pub const Edge = struct {
            to: Index,
            weight: Weight,
        };
        pub const Neighbors = std.ArrayListUnmanaged(Edge);

        nodes: []Neighbors,
        allocator: std.mem.Allocator,

        /// Create a graph with `node_count` nodes and no edges.
        pub fn init(allocator: std.mem.Allocator, node_count: usize) !Self {
            const nodes = try allocator.alloc(Neighbors, node_count);
            @memset(nodes, .empty);
            return .{ .nodes = nodes, .allocator = allocator };
        }

        pub fn deinit(self: *Self) void {
            for (self.nodes) |*n| n.deinit(self.allocator);
            self.allocator.free(self.nodes);
            self.* = undefined;
        }

        pub fn size(self: Self) usize {
            return self.nodes.len;
        }

        /// Append a directed edge `from -> to` in O(1) amortized (does not deduplicate).
        pub fn addEdge(self: *Self, from: Index, to: Index, weight: Weight) !void {
            std.debug.assert(to < self.nodes.len);
            try self.nodes[from].append(self.allocator, .{ .to = to, .weight = weight });
        }

        /// Insert or overwrite the directed edge `from -> to` in O(degree).
        pub fn setEdge(self: *Self, from: Index, to: Index, weight: Weight) !void {
            std.debug.assert(to < self.nodes.len);
            for (self.nodes[from].items) |*e| {
                if (e.to == to) {
                    e.weight = weight;
                    return;
                }
            }
            try self.nodes[from].append(self.allocator, .{ .to = to, .weight = weight });
        }

        pub fn addUndirectedEdge(self: *Self, u: Index, v: Index, weight: Weight) !void {
            try self.addEdge(u, v, weight);
            try self.addEdge(v, u, weight);
        }

        /// Remove the first directed edge `from -> to` via swap-remove in O(degree).
        pub fn removeEdge(self: *Self, from: Index, to: Index) bool {
            for (self.nodes[from].items, 0..) |e, i| {
                if (e.to == to) {
                    _ = self.nodes[from].swapRemove(i);
                    return true;
                }
            }
            return false;
        }

        /// Remove both directions of an edge between `u` and `v`.
        pub fn removeUndirectedEdge(self: *Self, u: Index, v: Index) bool {
            const uv = self.removeEdge(u, v);
            const vu = self.removeEdge(v, u);
            return uv or vu;
        }

        pub fn hasEdge(self: Self, from: Index, to: Index) bool {
            return self.getWeight(from, to) != null;
        }

        pub fn getWeight(self: Self, from: Index, to: Index) ?Weight {
            for (self.nodes[from].items) |e| {
                if (e.to == to) return e.weight;
            }
            return null;
        }

        pub fn degree(self: Self, node: Index) usize {
            return self.nodes[node].items.len;
        }

        /// Return the contiguous slice of outgoing edges from `node`.
        pub fn neighbors(self: Self, node: Index) []const Edge {
            return self.nodes[node].items;
        }

        /// Breadth-first traversal from `start`, ignoring edge weights.
        ///
        /// Calls `visitFn(context, visit)` once per reachable node in BFS
        /// order, where `visit.from` is the predecessor (`null` for `start`)
        /// and `visit.depth` is the number of edges from `start`.
        pub fn bfs(
            self: Self,
            gpa: std.mem.Allocator,
            start: Index,
            context: anytype,
            comptime visitFn: fn (@TypeOf(context), visit: Self.Visit) Action,
        ) !void {
            const visited = try gpa.alloc(bool, self.nodes.len);
            defer gpa.free(visited);
            @memset(visited, false);

            var queue = try ArrayQueue(Self.Visit).initCapacity(gpa, self.nodes.len);
            defer queue.deinit();

            visited[start] = true;
            try queue.enqueue(.{ .node = start, .from = null, .depth = 0 });

            while (queue.dequeue()) |item| {
                switch (visitFn(context, item)) {
                    .stop => return,
                    .skip => continue,
                    .@"continue" => {},
                }
                for (self.nodes[item.node].items) |edge| {
                    if (visited[edge.to]) continue;
                    visited[edge.to] = true;
                    try queue.enqueue(.{ .node = edge.to, .from = item.node, .depth = item.depth + 1 });
                }
            }
        }
    };
}

test "AdjacencyList add, query and remove edges" {
    var graph = try AdjacencyList(u32).init(std.testing.allocator, 4);
    defer graph.deinit();

    try graph.addEdge(0, 1, 5);
    try graph.addUndirectedEdge(1, 2, 3);

    try std.testing.expectEqual(@as(usize, 4), graph.size());
    try std.testing.expect(graph.hasEdge(0, 1));
    try std.testing.expect(!graph.hasEdge(1, 0));
    try std.testing.expect(graph.hasEdge(1, 2) and graph.hasEdge(2, 1));
    try std.testing.expectEqual(@as(?u32, 5), graph.getWeight(0, 1));
    try std.testing.expectEqual(@as(?u32, null), graph.getWeight(0, 3));

    // Overwrite keeps a single edge.
    try graph.addEdge(0, 1, 7);
    try std.testing.expectEqual(@as(?u32, 7), graph.getWeight(0, 1));
    try std.testing.expectEqual(@as(usize, 1), graph.degree(0));

    try std.testing.expect(graph.removeEdge(0, 1));
    try std.testing.expect(!graph.removeEdge(0, 1));
    try std.testing.expect(graph.removeUndirectedEdge(2, 1));
    try std.testing.expect(!graph.hasEdge(1, 2) and !graph.hasEdge(2, 1));
}

test "AdjacencyList neighbors iterates outgoing edges" {
    var graph = try AdjacencyList(i64).init(std.testing.allocator, 4);
    defer graph.deinit();

    try graph.addEdge(0, 1, 10);
    try graph.addEdge(0, 2, 20);
    try graph.addEdge(0, 3, 30);
    try graph.addEdge(1, 0, 99);

    var sum: i64 = 0;
    var count: usize = 0;
    var it = graph.neighbors(0);
    while (it.next()) |entry| {
        try std.testing.expect(entry.key_ptr.* != 0);
        sum += entry.value_ptr.*;
        count += 1;
    }
    try std.testing.expectEqual(@as(usize, 3), count);
    try std.testing.expectEqual(@as(i64, 60), sum);

    var empty = graph.neighbors(3);
    try std.testing.expectEqual(null, empty.next());
}

test "AdjacencyList bfs visits in order with depths, skip and stop" {
    // 0 - 1 - 2 - 3
    //     |
    //     4 - 5
    var graph = try AdjacencyList(u1).init(std.testing.allocator, 7);
    defer graph.deinit();
    try graph.addUndirectedEdge(0, 1, 1);
    try graph.addUndirectedEdge(1, 2, 1);
    try graph.addUndirectedEdge(2, 3, 1);
    try graph.addUndirectedEdge(1, 4, 1);
    try graph.addUndirectedEdge(4, 5, 1);

    const Recorder = struct {
        depths: [7]?usize = @splat(null),
        parents: [7]?usize = @splat(null),
        count: usize = 0,
        skip_node: ?usize = null,
        stop_node: ?usize = null,

        fn visit(self: *@This(), v: Visit) Action {
            self.depths[v.node] = v.depth;
            self.parents[v.node] = v.from;
            self.count += 1;
            if (self.stop_node == v.node) return .stop;
            if (self.skip_node == v.node) return .skip;
            return .@"continue";
        }
    };

    var full = Recorder{};
    try graph.bfs(std.testing.allocator, 0, &full, Recorder.visit);
    try std.testing.expectEqualSlices(?usize, &.{ 0, 1, 2, 3, 2, 3, null }, &full.depths);
    try std.testing.expectEqualSlices(?usize, &.{ null, 0, 1, 2, 1, 4, null }, &full.parents);
    try std.testing.expectEqual(@as(usize, 6), full.count);

    var skipped = Recorder{ .skip_node = 4 };
    try graph.bfs(std.testing.allocator, 0, &skipped, Recorder.visit);
    try std.testing.expectEqual(@as(?usize, 2), skipped.depths[4]);
    try std.testing.expectEqual(@as(?usize, null), skipped.depths[5]);

    var stopped = Recorder{ .stop_node = 1 };
    try graph.bfs(std.testing.allocator, 0, &stopped, Recorder.visit);
    try std.testing.expectEqual(@as(usize, 2), stopped.count);

    // Stateless visitor with a void context.
    try graph.bfs(std.testing.allocator, 3, {}, struct {
        fn f(_: void, _: Visit) Action {
            return .@"continue";
        }
    }.f);
}

test "ArrayAdjacencyList add, set, query, remove and bfs" {
    var graph = try ArrayAdjacencyList(u32).init(std.testing.allocator, 5);
    defer graph.deinit();

    try graph.addEdge(0, 1, 5);
    try graph.addUndirectedEdge(1, 2, 3);
    try graph.addEdge(2, 3, 9);

    try std.testing.expectEqual(@as(usize, 5), graph.size());
    try std.testing.expect(graph.hasEdge(0, 1));
    try std.testing.expect(!graph.hasEdge(1, 0));
    try std.testing.expectEqual(@as(?u32, 5), graph.getWeight(0, 1));
    try std.testing.expectEqual(@as(?u32, null), graph.getWeight(0, 4));
    try std.testing.expectEqual(@as(usize, 1), graph.degree(1));
    try std.testing.expectEqual(@as(usize, 2), graph.degree(2));

    // setEdge overwrites existing edge without duplicating.
    try graph.setEdge(0, 1, 7);
    try std.testing.expectEqual(@as(?u32, 7), graph.getWeight(0, 1));
    try std.testing.expectEqual(@as(usize, 1), graph.degree(0));
    try std.testing.expectEqual(@as(usize, 1), graph.neighbors(0).len);

    // BFS reaches 0 -> 1 -> 2 -> 3 (4 unreachable).
    const Recorder = struct {
        depths: [5]?usize = @splat(null),
        parents: [5]?usize = @splat(null),
        fn visit(self: *@This(), v: Visit) Action {
            self.depths[v.node] = v.depth;
            self.parents[v.node] = v.from;
            return .@"continue";
        }
    };
    var rec = Recorder{};
    try graph.bfs(std.testing.allocator, 0, &rec, Recorder.visit);
    try std.testing.expectEqualSlices(?usize, &.{ 0, 1, 2, 3, null }, &rec.depths);
    try std.testing.expectEqualSlices(?usize, &.{ null, 0, 1, 2, null }, &rec.parents);

    try std.testing.expect(graph.removeEdge(0, 1));
    try std.testing.expect(!graph.removeEdge(0, 1));
    try std.testing.expect(graph.removeUndirectedEdge(1, 2));
    try std.testing.expect(!graph.hasEdge(1, 2) and !graph.hasEdge(2, 1));
}
