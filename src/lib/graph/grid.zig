const std = @import("std");
const ArrayQueue = @import("../ds/queue.zig").ArrayQueue;
const ArrayStack = @import("../ds/stack.zig").ArrayStack;
const floyd_warshall = @import("floyd_warshall.zig");
pub const Action = @import("core.zig").Action;

/// 2D grid coordinate in row-major order.
pub const Coord = struct {
    row: usize,
    col: usize,
};

/// Neighbor connectivity for a 2D grid.
pub const Connectivity = enum {
    /// 4 cardinal neighbors (up, right, down, left).
    four,
    /// 8 cardinal and diagonal neighbors.
    eight,
};

/// Signed row/column step delta.
pub const Delta = struct {
    dr: isize,
    dc: isize,
};

/// 8-way direction on a 2D grid (row increases downward, col increases rightward).
pub const Direction = enum {
    up,
    up_right,
    right,
    down_right,
    down,
    down_left,
    left,
    up_left,

    pub const cardinal = [_]Direction{ .up, .right, .down, .left };
    pub const all = [_]Direction{
        .up,
        .up_right,
        .right,
        .down_right,
        .down,
        .down_left,
        .left,
        .up_left,
    };

    pub fn delta(self: Direction) Delta {
        return switch (self) {
            .up => .{ .dr = -1, .dc = 0 },
            .up_right => .{ .dr = -1, .dc = 1 },
            .right => .{ .dr = 0, .dc = 1 },
            .down_right => .{ .dr = 1, .dc = 1 },
            .down => .{ .dr = 1, .dc = 0 },
            .down_left => .{ .dr = 1, .dc = -1 },
            .left => .{ .dr = 0, .dc = -1 },
            .up_left => .{ .dr = -1, .dc = -1 },
        };
    }

    pub fn opposite(self: Direction) Direction {
        return switch (self) {
            .up => .down,
            .up_right => .down_left,
            .right => .left,
            .down_right => .up_left,
            .down => .up,
            .down_left => .up_right,
            .left => .right,
            .up_left => .down_right,
        };
    }

    /// Rotate 90 degrees clockwise.
    pub fn turnRight(self: Direction) Direction {
        return switch (self) {
            .up => .right,
            .up_right => .down_right,
            .right => .down,
            .down_right => .down_left,
            .down => .left,
            .down_left => .up_left,
            .left => .up,
            .up_left => .up_right,
        };
    }

    /// Rotate 90 degrees counter-clockwise.
    pub fn turnLeft(self: Direction) Direction {
        return switch (self) {
            .up => .left,
            .up_right => .up_left,
            .right => .up,
            .down_right => .up_right,
            .down => .right,
            .down_left => .down_right,
            .left => .down,
            .up_left => .down_left,
        };
    }
};

/// 2D grid graph backed by a contiguous row-major slice of cell values `T`.
///
/// Edges are implicit between adjacent cells according to `connectivity`
/// (default `.four`). Traversals (`bfs`, `dfs`) accept an optional `canStepFn`
/// predicate, and `floydWarshall` accepts an optional `weightFn`, to model
/// walls, terrain costs, height limits, or one-way transitions.
///
/// Example:
///   var grid = try Grid2D(u8).fromString(allocator, "...\n.#.\n...");
///   defer grid.deinit();
///   var it = grid.neighbors(.{ .row = 0, .col = 0 });
///   while (it.next()) |pos| { _ = grid.get(pos); }
pub fn Grid2D(comptime T: type) type {
    return struct {
        const Self = @This();

        pub const Step = struct {
            from: Coord,
            from_val: T,
            to: Coord,
            to_val: T,
            dir: Direction,
        };

        pub const Visit = struct {
            pos: Coord,
            value: T,
            from: ?Coord,
            depth: usize,
        };

        pub const NeighborIterator = struct {
            grid: Self,
            origin: Coord,
            dirs: []const Direction,
            index: usize = 0,

            pub fn next(self: *NeighborIterator) ?Coord {
                while (self.index < self.dirs.len) {
                    const dir = self.dirs[self.index];
                    self.index += 1;
                    if (self.grid.step(self.origin, dir)) |coord| {
                        return coord;
                    }
                }
                return null;
            }
        };

        data: []T,
        rows: usize,
        cols: usize,
        connectivity: Connectivity = .four,
        allocator: std.mem.Allocator,

        /// Allocate a `rows x cols` grid with undefined cell values.
        pub fn init(allocator: std.mem.Allocator, rows: usize, cols: usize) !Self {
            if (rows == 0 or cols == 0) return error.InvalidDimensions;
            const total = try std.math.mul(usize, rows, cols);
            return .{
                .data = try allocator.alloc(T, total),
                .rows = rows,
                .cols = cols,
                .connectivity = .four,
                .allocator = allocator,
            };
        }

        /// Allocate a `rows x cols` grid initialized with `value` everywhere.
        pub fn initDefault(allocator: std.mem.Allocator, rows: usize, cols: usize, value: T) !Self {
            const grid = try Self.init(allocator, rows, cols);
            @memset(grid.data, value);
            return grid;
        }

        fn measureString(trimmed: []const u8) !struct { rows: usize, cols: usize } {
            if (trimmed.len == 0) return error.EmptyInput;

            var rows: usize = 0;
            var cols: usize = 0;
            var count_it = std.mem.splitScalar(u8, trimmed, '\n');
            while (count_it.next()) |raw_line| {
                const line = std.mem.trimEnd(u8, raw_line, "\r");
                if (rows == 0) {
                    if (line.len == 0) return error.EmptyInput;
                    cols = line.len;
                } else if (line.len != cols) {
                    return error.RaggedGrid;
                }
                rows += 1;
            }
            return .{ .rows = rows, .cols = cols };
        }

        /// Parse a newline-delimited ASCII grid into a `Grid2D(u8)`.
        /// Trims trailing `\r`/`\n` and rejects empty or ragged inputs.
        pub fn fromString(allocator: std.mem.Allocator, input: []const u8) !Self {
            comptime {
                if (T != u8) @compileError("Grid2D.fromString is only available for Grid2D(u8); use parseFromString for other cell types");
            }

            const trimmed = std.mem.trimEnd(u8, input, "\r\n");
            const dims = try measureString(trimmed);

            const grid = try Self.init(allocator, dims.rows, dims.cols);
            var copy_it = std.mem.splitScalar(u8, trimmed, '\n');
            var r: usize = 0;
            while (copy_it.next()) |raw_line| : (r += 1) {
                const line = std.mem.trimEnd(u8, raw_line, "\r");
                @memcpy(grid.data[r * dims.cols .. (r + 1) * dims.cols], line);
            }
            return grid;
        }

        /// Parse a newline-delimited ASCII grid into a `Grid2D(T)` by converting
        /// each byte with `parseFn(context, pos, ch)`.
        /// Trims trailing `\r`/`\n` and rejects empty or ragged inputs.
        /// Pass `{}` as `context` for stateless parsers, or a pointer to record
        /// state (such as start/end coordinates) during parsing.
        pub fn parseFromString(
            allocator: std.mem.Allocator,
            input: []const u8,
            context: anytype,
            comptime parseFn: fn (@TypeOf(context), pos: Coord, ch: u8) anyerror!T,
        ) !Self {
            const trimmed = std.mem.trimEnd(u8, input, "\r\n");
            const dims = try measureString(trimmed);

            var grid = try Self.init(allocator, dims.rows, dims.cols);
            errdefer grid.deinit();

            var line_it = std.mem.splitScalar(u8, trimmed, '\n');
            var r: usize = 0;
            while (line_it.next()) |raw_line| : (r += 1) {
                const line = std.mem.trimEnd(u8, raw_line, "\r");
                for (line, 0..) |ch, c| {
                    grid.data[r * dims.cols + c] = try parseFn(context, .{ .row = r, .col = c }, ch);
                }
            }
            return grid;
        }

        pub fn deinit(self: *Self) void {
            self.allocator.free(self.data);
            self.* = undefined;
        }

        /// Total number of cells (`rows * cols`).
        pub fn size(self: Self) usize {
            return self.data.len;
        }

        /// Flat row-major index into `data` for `pos`.
        pub fn flatIndex(self: Self, pos: Coord) usize {
            std.debug.assert(pos.row < self.rows and pos.col < self.cols);
            return pos.row * self.cols + pos.col;
        }

        /// Whether signed `(row, col)` lies within the grid bounds.
        pub fn inBounds(self: Self, row: isize, col: isize) bool {
            return row >= 0 and col >= 0 and row < self.rows and col < self.cols;
        }

        /// Step one cell from `pos` in direction `dir`, or `null` if out of bounds.
        pub fn step(self: Self, pos: Coord, dir: Direction) ?Coord {
            std.debug.assert(pos.row < self.rows and pos.col < self.cols);
            const d = dir.delta();
            const nr = @as(isize, @intCast(pos.row)) + d.dr;
            const nc = @as(isize, @intCast(pos.col)) + d.dc;
            if (!self.inBounds(nr, nc)) return null;
            return .{ .row = @intCast(nr), .col = @intCast(nc) };
        }

        pub fn get(self: Self, pos: Coord) T {
            return self.data[self.flatIndex(pos)];
        }

        pub fn set(self: *Self, pos: Coord, value: T) void {
            self.data[self.flatIndex(pos)] = value;
        }

        pub fn getPtr(self: *Self, pos: Coord) *T {
            return &self.data[self.flatIndex(pos)];
        }

        fn connectivityDirs(self: Self) []const Direction {
            return switch (self.connectivity) {
                .four => &Direction.cardinal,
                .eight => &Direction.all,
            };
        }

        /// Iterate the in-bounds neighbors of `pos` according to `self.connectivity`.
        pub fn neighbors(self: Self, pos: Coord) NeighborIterator {
            std.debug.assert(pos.row < self.rows and pos.col < self.cols);
            return .{
                .grid = self,
                .origin = pos,
                .dirs = self.connectivityDirs(),
            };
        }

        /// Breadth-first traversal from `start`.
        ///
        /// If `canStepFn` is non-null, a neighbor `to` is only enqueued when
        /// `canStepFn(context, step)` returns `true`.
        /// Calls `visitFn(context, visit)` once per reachable cell in BFS
        /// order, where `visit.from` is the predecessor (`null` for `start`)
        /// and `visit.depth` is the shortest step count from `start`.
        pub fn bfs(
            self: Self,
            gpa: std.mem.Allocator,
            start: Coord,
            context: anytype,
            comptime canStepFn: ?fn (@TypeOf(context), step: Step) bool,
            comptime visitFn: fn (@TypeOf(context), visit: Visit) Action,
        ) !void {
            const Item = struct { pos: Coord, from: ?Coord, depth: usize };

            const visited = try gpa.alloc(bool, self.size());
            defer gpa.free(visited);
            @memset(visited, false);

            var queue = try ArrayQueue(Item).initCapacity(gpa, self.size());
            defer queue.deinit();

            visited[self.flatIndex(start)] = true;
            try queue.enqueue(.{ .pos = start, .from = null, .depth = 0 });

            while (queue.dequeue()) |item| {
                const cur_val = self.get(item.pos);
                switch (visitFn(context, .{
                    .pos = item.pos,
                    .value = cur_val,
                    .from = item.from,
                    .depth = item.depth,
                })) {
                    .stop => return,
                    .skip => continue,
                    .@"continue" => {},
                }
                for (self.connectivityDirs()) |dir| {
                    const next_pos = self.step(item.pos, dir) orelse continue;
                    const idx = self.flatIndex(next_pos);
                    if (visited[idx]) continue;
                    if (canStepFn) |pred| {
                        if (!pred(context, .{
                            .from = item.pos,
                            .from_val = cur_val,
                            .to = next_pos,
                            .to_val = self.get(next_pos),
                            .dir = dir,
                        })) continue;
                    }
                    visited[idx] = true;
                    try queue.enqueue(.{ .pos = next_pos, .from = item.pos, .depth = item.depth + 1 });
                }
            }
        }

        /// Iterative depth-first traversal from `start`.
        ///
        /// If `canStepFn` is non-null, a neighbor `to` is only pushed when
        /// `canStepFn(context, step)` returns `true`.
        /// Calls `visitFn(context, visit)` once per reachable cell in DFS
        /// order, where `visit.from` is the predecessor (`null` for `start`)
        /// and `visit.depth` is the step depth along the explored path.
        pub fn dfs(
            self: Self,
            gpa: std.mem.Allocator,
            start: Coord,
            context: anytype,
            comptime canStepFn: ?fn (@TypeOf(context), step: Step) bool,
            comptime visitFn: fn (@TypeOf(context), visit: Visit) Action,
        ) !void {
            const Item = struct { pos: Coord, from: ?Coord, depth: usize };

            const visited = try gpa.alloc(bool, self.size());
            defer gpa.free(visited);
            @memset(visited, false);

            var stack = try ArrayStack(Item).initCapacity(gpa, self.size());
            defer stack.deinit();

            try stack.push(.{ .pos = start, .from = null, .depth = 0 });

            while (stack.pop()) |item| {
                const idx = self.flatIndex(item.pos);
                if (visited[idx]) continue;
                visited[idx] = true;

                const cur_val = self.get(item.pos);
                switch (visitFn(context, .{
                    .pos = item.pos,
                    .value = cur_val,
                    .from = item.from,
                    .depth = item.depth,
                })) {
                    .stop => return,
                    .skip => continue,
                    .@"continue" => {},
                }
                for (self.connectivityDirs()) |dir| {
                    const next_pos = self.step(item.pos, dir) orelse continue;
                    if (visited[self.flatIndex(next_pos)]) continue;
                    if (canStepFn) |pred| {
                        if (!pred(context, .{
                            .from = item.pos,
                            .from_val = cur_val,
                            .to = next_pos,
                            .to_val = self.get(next_pos),
                            .dir = dir,
                        })) continue;
                    }
                    try stack.push(.{ .pos = next_pos, .from = item.pos, .depth = item.depth + 1 });
                }
            }
        }

        /// Build an all-pairs shortest-path solver (`FloydWarshall(Weight)`) from
        /// the grid's cells and `self.connectivity`.
        ///
        /// If `weightFn` is non-null, a directed edge `step.from -> step.to` is
        /// added whenever `weightFn(context, step)` returns a non-null weight
        /// (`null` treats the transition as impassable). If `weightFn` is `null`,
        /// every in-bounds neighbor step has unit weight `1`.
        ///
        /// Distances are computed lazily on the first call to `run`,
        /// `distanceBetween`, or `hasPath`, and extra edges (such as portals or
        /// shortcuts) can be added or removed on the returned solver.
        pub fn floydWarshall(
            self: Self,
            comptime Weight: type,
            gpa: std.mem.Allocator,
            context: anytype,
            comptime weightFn: ?fn (@TypeOf(context), step: Step) ?Weight,
        ) !FloydWarshall(Weight) {
            var fw = try FloydWarshall(Weight).init(gpa, self.rows, self.cols);
            errdefer fw.deinit();

            for (0..self.rows) |r| {
                for (0..self.cols) |c| {
                    const from: Coord = .{ .row = r, .col = c };
                    const from_val = self.get(from);

                    for (self.connectivityDirs()) |dir| {
                        const to = self.step(from, dir) orelse continue;
                        const weight: Weight = if (weightFn) |wfn|
                            wfn(context, .{
                                .from = from,
                                .from_val = from_val,
                                .to = to,
                                .to_val = self.get(to),
                                .dir = dir,
                            }) orelse continue
                        else
                            1;
                        try fw.addEdge(from, to, weight);
                    }
                }
            }

            return fw;
        }
    };
}

/// All-pairs shortest paths on a 2D grid using the Floyd–Warshall algorithm.
///
/// Mirrors `floyd_warshall.FloydWarshall(Weight)` with `Coord` endpoints instead
/// of flat indices. Lazily computes and caches the distance matrix on the first
/// call to `run`, `distanceBetween`, or `hasPath`, and invalidates the cache
/// whenever edges are added or removed.
///
/// Build from an existing grid via `Grid2D.floydWarshall`, or construct an
/// empty `rows x cols` grid graph directly with `init`.
///
/// Example:
///   var grid = try Grid2D(u8).fromString(allocator, "...\n.#.\n...");
///   defer grid.deinit();
///   var fw = try grid.floydWarshall(u32, allocator, {}, struct {
///       fn weight(_: void, s: Grid2D(u8).Step) ?u32 {
///           return if (s.to_val != '#') 1 else null;
///       }
///   }.weight);
///   defer fw.deinit();
///   const d = try fw.distanceBetween(.{ .row = 0, .col = 0 }, .{ .row = 2, .col = 2 });
pub fn FloydWarshall(comptime Weight: type) type {
    return struct {
        const Self = @This();
        const Inner = floyd_warshall.FloydWarshall(Weight);
        pub const Inf: Weight = Inner.Inf;

        rows: usize,
        cols: usize,
        inner: Inner,

        /// Create an empty `rows x cols` grid graph with all edges initially unreachable.
        pub fn init(allocator: std.mem.Allocator, rows: usize, cols: usize) !Self {
            if (rows == 0 or cols == 0) return error.InvalidDimensions;
            const total = try std.math.mul(usize, rows, cols);
            return .{
                .rows = rows,
                .cols = cols,
                .inner = try Inner.init(allocator, total),
            };
        }

        pub fn deinit(self: *Self) void {
            self.inner.deinit();
            self.* = undefined;
        }

        /// Total number of cells (`rows * cols`).
        pub fn size(self: Self) usize {
            return self.inner.size;
        }

        /// Flat row-major index for `pos`.
        pub fn flatIndex(self: Self, pos: Coord) usize {
            std.debug.assert(pos.row < self.rows and pos.col < self.cols);
            return pos.row * self.cols + pos.col;
        }

        pub fn addEdge(self: *Self, from: Coord, to: Coord, weight: Weight) !void {
            try self.inner.addEdge(self.flatIndex(from), self.flatIndex(to), weight);
        }

        pub fn addUndirectedEdge(self: *Self, from: Coord, to: Coord, weight: Weight) !void {
            try self.inner.addUndirectedEdge(self.flatIndex(from), self.flatIndex(to), weight);
        }

        pub fn removeEdge(self: *Self, from: Coord, to: Coord) !void {
            try self.inner.removeEdge(self.flatIndex(from), self.flatIndex(to));
        }

        pub fn removeUndirectedEdge(self: *Self, from: Coord, to: Coord) !void {
            try self.inner.removeUndirectedEdge(self.flatIndex(from), self.flatIndex(to));
        }

        pub fn distanceBetween(self: *Self, from: Coord, to: Coord) !Weight {
            return self.inner.distanceBetween(self.flatIndex(from), self.flatIndex(to));
        }

        pub fn hasEdge(self: Self, from: Coord, to: Coord) bool {
            return self.inner.hasEdge(self.flatIndex(from), self.flatIndex(to));
        }

        pub fn hasPath(self: *Self, from: Coord, to: Coord) !bool {
            return self.inner.hasPath(self.flatIndex(from), self.flatIndex(to));
        }

        /// Compute all-pairs shortest paths if not already cached.
        pub fn run(self: *Self) !void {
            try self.inner.run();
        }
    };
}

const testing = std.testing;

test "Direction helpers" {
    try testing.expectEqual(Delta{ .dr = -1, .dc = 0 }, Direction.up.delta());
    try testing.expectEqual(Delta{ .dr = 1, .dc = 1 }, Direction.down_right.delta());

    for (Direction.all) |dir| {
        try testing.expectEqual(dir, dir.opposite().opposite());
        try testing.expectEqual(dir, dir.turnRight().turnLeft());
        try testing.expectEqual(dir, dir.turnRight().turnRight().turnRight().turnRight());
        try testing.expectEqual(dir.opposite(), dir.turnRight().turnRight());
    }
}

test "Grid2D init, initDefault, access and bounds" {
    var grid = try Grid2D(i32).initDefault(testing.allocator, 2, 3, 7);
    defer grid.deinit();

    try testing.expectEqual(@as(usize, 2), grid.rows);
    try testing.expectEqual(@as(usize, 3), grid.cols);
    try testing.expectEqual(@as(usize, 6), grid.size());
    try testing.expectEqual(Connectivity.four, grid.connectivity);
    try testing.expectEqual(@as(i32, 7), grid.get(.{ .row = 1, .col = 2 }));

    grid.set(.{ .row = 0, .col = 1 }, 42);
    grid.getPtr(.{ .row = 1, .col = 0 }).* = 99;
    try testing.expectEqual(@as(i32, 42), grid.get(.{ .row = 0, .col = 1 }));
    try testing.expectEqual(@as(i32, 99), grid.get(.{ .row = 1, .col = 0 }));

    try testing.expect(grid.inBounds(0, 0));
    try testing.expect(grid.inBounds(1, 2));
    try testing.expect(!grid.inBounds(-1, 0));
    try testing.expect(!grid.inBounds(2, 0));
    try testing.expect(!grid.inBounds(0, 3));

    try testing.expectEqual(@as(?Coord, null), grid.step(.{ .row = 0, .col = 0 }, .up));
    try testing.expectEqual(@as(?Coord, .{ .row = 0, .col = 1 }), grid.step(.{ .row = 0, .col = 0 }, .right));

    try testing.expectError(error.InvalidDimensions, Grid2D(u8).init(testing.allocator, 0, 3));
    try testing.expectError(error.InvalidDimensions, Grid2D(u8).init(testing.allocator, 3, 0));
}

test "Grid2D fromString parses and validates" {
    var grid = try Grid2D(u8).fromString(testing.allocator, "abc\r\ndef\n");
    defer grid.deinit();

    try testing.expectEqual(@as(usize, 2), grid.rows);
    try testing.expectEqual(@as(usize, 3), grid.cols);
    try testing.expectEqual(@as(u8, 'a'), grid.get(.{ .row = 0, .col = 0 }));
    try testing.expectEqual(@as(u8, 'f'), grid.get(.{ .row = 1, .col = 2 }));

    try testing.expectError(error.EmptyInput, Grid2D(u8).fromString(testing.allocator, ""));
    try testing.expectError(error.EmptyInput, Grid2D(u8).fromString(testing.allocator, "\n\n"));
    try testing.expectError(error.RaggedGrid, Grid2D(u8).fromString(testing.allocator, "abc\nde\n"));
}

test "Grid2D parseFromString converts cells, tracks context, and cleans up on error" {
    const parseBool = struct {
        fn parse(_: void, _: Coord, ch: u8) !bool {
            return switch (ch) {
                '#' => true,
                '.' => false,
                else => error.InvalidCell,
            };
        }
    }.parse;

    var walls = try Grid2D(bool).parseFromString(testing.allocator, "#.#\r\n..#\n", {}, parseBool);
    defer walls.deinit();

    try testing.expectEqual(@as(usize, 2), walls.rows);
    try testing.expectEqual(@as(usize, 3), walls.cols);
    try testing.expectEqual(true, walls.get(.{ .row = 0, .col = 0 }));
    try testing.expectEqual(false, walls.get(.{ .row = 0, .col = 1 }));
    try testing.expectEqual(false, walls.get(.{ .row = 1, .col = 0 }));
    try testing.expectEqual(true, walls.get(.{ .row = 1, .col = 2 }));

    // Stateful context recording start/end coordinates while parsing into an enum.
    const Tile = enum { wall, floor };
    const ParseState = struct {
        start: ?Coord = null,
        end: ?Coord = null,
        wall_count: usize = 0,

        fn parse(self: *@This(), pos: Coord, ch: u8) !Tile {
            return switch (ch) {
                '#' => {
                    self.wall_count += 1;
                    return .wall;
                },
                '.' => .floor,
                'S' => {
                    self.start = pos;
                    return .floor;
                },
                'E' => {
                    self.end = pos;
                    return .floor;
                },
                else => error.InvalidCell,
            };
        }
    };

    var state = ParseState{};
    var map = try Grid2D(Tile).parseFromString(testing.allocator, "S.#\n#.E\n", &state, ParseState.parse);
    defer map.deinit();

    try testing.expectEqual(@as(?Coord, .{ .row = 0, .col = 0 }), state.start);
    try testing.expectEqual(@as(?Coord, .{ .row = 1, .col = 2 }), state.end);
    try testing.expectEqual(@as(usize, 2), state.wall_count);
    try testing.expectEqual(Tile.floor, map.get(.{ .row = 0, .col = 0 }));
    try testing.expectEqual(Tile.wall, map.get(.{ .row = 0, .col = 2 }));
    try testing.expectEqual(Tile.wall, map.get(.{ .row = 1, .col = 0 }));
    try testing.expectEqual(Tile.floor, map.get(.{ .row = 1, .col = 2 }));

    // Validation & mid-parse error (testing.allocator verifies no leak).
    try testing.expectError(error.InvalidCell, Grid2D(bool).parseFromString(testing.allocator, "#.#\n.?#\n", {}, parseBool));
    try testing.expectError(error.EmptyInput, Grid2D(bool).parseFromString(testing.allocator, "", {}, parseBool));
    try testing.expectError(error.RaggedGrid, Grid2D(bool).parseFromString(testing.allocator, "#.#\n..\n", {}, parseBool));
}

test "Grid2D neighbors respects runtime connectivity" {
    var grid = try Grid2D(u8).initDefault(testing.allocator, 3, 3, '.');
    defer grid.deinit();

    // Center cell: 4 cardinal neighbors.
    var count: usize = 0;
    var it4 = grid.neighbors(.{ .row = 1, .col = 1 });
    while (it4.next()) |_| count += 1;
    try testing.expectEqual(@as(usize, 4), count);

    // Corner cell: 2 cardinal neighbors.
    count = 0;
    var corner4 = grid.neighbors(.{ .row = 0, .col = 0 });
    while (corner4.next()) |_| count += 1;
    try testing.expectEqual(@as(usize, 2), count);

    // Switch connectivity at runtime to 8-way.
    grid.connectivity = .eight;
    count = 0;
    var it8 = grid.neighbors(.{ .row = 1, .col = 1 });
    while (it8.next()) |_| count += 1;
    try testing.expectEqual(@as(usize, 8), count);

    count = 0;
    var corner8 = grid.neighbors(.{ .row = 0, .col = 0 });
    while (corner8.next()) |_| count += 1;
    try testing.expectEqual(@as(usize, 3), count);
}

test "Grid2D bfs with canStepFn, from, skip, stop and runtime connectivity" {
    // S . # .
    // . # . .
    // . . . E
    const map =
        \\S.#.
        \\.#..
        \\...E
    ;
    var grid = try Grid2D(u8).fromString(testing.allocator, map);
    defer grid.deinit();

    const State = struct {
        depths: [12]?usize = @splat(null),
        parents: [12]?Coord = @splat(null),
        found_end: ?usize = null,
        count: usize = 0,
        skip_pos: ?Coord = null,
        stop_pos: ?Coord = null,

        fn canStep(_: *@This(), step: Grid2D(u8).Step) bool {
            return step.to_val != '#';
        }

        fn visit(self: *@This(), v: Grid2D(u8).Visit) Action {
            const idx = v.pos.row * 4 + v.pos.col;
            self.depths[idx] = v.depth;
            self.parents[idx] = v.from;
            if (v.value == 'E') self.found_end = v.depth;
            self.count += 1;
            if (self.stop_pos) |s| {
                if (s.row == v.pos.row and s.col == v.pos.col) return .stop;
            }
            if (self.skip_pos) |s| {
                if (s.row == v.pos.row and s.col == v.pos.col) return .skip;
            }
            return .@"continue";
        }
    };

    // 4-way BFS around walls: shortest path S(0,0) -> E(2,3) is 5 steps.
    var st4 = State{};
    try grid.bfs(testing.allocator, .{ .row = 0, .col = 0 }, &st4, State.canStep, State.visit);
    try testing.expectEqual(@as(?usize, 0), st4.depths[0]);
    try testing.expectEqual(@as(?Coord, null), st4.parents[0]);
    try testing.expectEqual(@as(?usize, null), st4.depths[0 * 4 + 2]); // wall '#'
    try testing.expectEqual(@as(?usize, null), st4.depths[1 * 4 + 1]); // wall '#'
    try testing.expectEqual(@as(?usize, 5), st4.depths[2 * 4 + 3]); // E
    try testing.expectEqual(@as(?usize, 5), st4.found_end);
    try testing.expectEqual(@as(usize, 10), st4.count);

    // Reconstruct path from E(2,3) back to S(0,0) using `from`.
    var steps: usize = 0;
    var cur: Coord = .{ .row = 2, .col = 3 };
    while (st4.parents[cur.row * 4 + cur.col]) |prev| {
        cur = prev;
        steps += 1;
    }
    try testing.expectEqual(Coord{ .row = 0, .col = 0 }, cur);
    try testing.expectEqual(@as(usize, 5), steps);

    // 8-way BFS: can step diagonally past the walls, reaching E(2,3) in 3 steps.
    grid.connectivity = .eight;
    var st8 = State{};
    try grid.bfs(testing.allocator, .{ .row = 0, .col = 0 }, &st8, State.canStep, State.visit);
    try testing.expectEqual(@as(?usize, 3), st8.depths[2 * 4 + 3]);

    // Skip prevents expanding past (1,0) on 4-way grid.
    grid.connectivity = .four;
    var skipped = State{ .skip_pos = .{ .row = 1, .col = 0 } };
    try grid.bfs(testing.allocator, .{ .row = 0, .col = 0 }, &skipped, State.canStep, State.visit);
    try testing.expectEqual(@as(?usize, 1), skipped.depths[1 * 4 + 0]);
    try testing.expectEqual(@as(?usize, null), skipped.depths[2 * 4 + 0]);

    // Stop halts immediately at (0,0).
    var stopped = State{ .stop_pos = .{ .row = 0, .col = 0 } };
    try grid.bfs(testing.allocator, .{ .row = 0, .col = 0 }, &stopped, State.canStep, State.visit);
    try testing.expectEqual(@as(usize, 1), stopped.count);

    // Null canStepFn visits every cell including walls.
    var all_count: usize = 0;
    try grid.bfs(testing.allocator, .{ .row = 0, .col = 0 }, &all_count, null, struct {
        fn visit(c: *usize, _: Grid2D(u8).Visit) Action {
            c.* += 1;
            return .@"continue";
        }
    }.visit);
    try testing.expectEqual(@as(usize, 12), all_count);
}

test "Grid2D dfs with height canStepFn, from, skip and stop" {
    // 1 2 5
    // 2 3 4
    // 5 4 5
    var grid = try Grid2D(u8).fromString(testing.allocator, "125\n234\n545");
    defer grid.deinit();

    // Only allow stepping to cells with value <= current + 1.
    const Recorder = struct {
        visited: [9]bool = @splat(false),
        parents: [9]?Coord = @splat(null),
        order: [9]Coord = undefined,
        max_val: u8 = 0,
        count: usize = 0,
        skip_pos: ?Coord = null,
        stop_pos: ?Coord = null,

        fn canStep(_: *@This(), step: Grid2D(u8).Step) bool {
            return step.to_val <= step.from_val + 1;
        }

        fn visit(self: *@This(), v: Grid2D(u8).Visit) Action {
            const idx = v.pos.row * 3 + v.pos.col;
            self.visited[idx] = true;
            self.parents[idx] = v.from;
            self.order[self.count] = v.pos;
            self.max_val = @max(self.max_val, v.value);
            self.count += 1;
            if (self.stop_pos) |s| {
                if (s.row == v.pos.row and s.col == v.pos.col) return .stop;
            }
            if (self.skip_pos) |s| {
                if (s.row == v.pos.row and s.col == v.pos.col) return .skip;
            }
            return .@"continue";
        }
    };

    // Every cell is reachable by climbing step-by-step (1 -> 2 -> 3 -> 4 -> 5).
    var full = Recorder{};
    try grid.dfs(testing.allocator, .{ .row = 0, .col = 0 }, &full, Recorder.canStep, Recorder.visit);
    try testing.expectEqual(@as(usize, 9), full.count);
    try testing.expectEqual(@as(u8, '5'), full.max_val);
    for (full.visited) |v| try testing.expect(v);
    try testing.expectEqual(@as(?Coord, null), full.parents[0]);

    // Depth-first check: after visiting (0,0), the 2nd visited cell must come
    // from (0,0), and the 3rd must come from the 2nd (depth 2).
    const p1 = full.order[1];
    const p2 = full.order[2];
    try testing.expectEqual(@as(?Coord, .{ .row = 0, .col = 0 }), full.parents[p1.row * 3 + p1.col]);
    try testing.expectEqual(@as(?Coord, p1), full.parents[p2.row * 3 + p2.col]);

    // Stop after 2 visits.
    var stopped = Recorder{ .stop_pos = p1 };
    try grid.dfs(testing.allocator, .{ .row = 0, .col = 0 }, &stopped, Recorder.canStep, Recorder.visit);
    try testing.expectEqual(@as(usize, 2), stopped.count);

    // Skip on start visits only start.
    var skipped = Recorder{ .skip_pos = .{ .row = 0, .col = 0 } };
    try grid.dfs(testing.allocator, .{ .row = 0, .col = 0 }, &skipped, Recorder.canStep, Recorder.visit);
    try testing.expectEqual(@as(usize, 1), skipped.count);
}

test "Grid2D floydWarshall with walls, connectivity and null weightFn" {
    // S . # .
    // . # . .
    // . . . E
    const map =
        \\S.#.
        \\.#..
        \\...E
    ;
    var grid = try Grid2D(u8).fromString(testing.allocator, map);
    defer grid.deinit();

    const stepWeight = struct {
        fn f(_: void, s: Grid2D(u8).Step) ?u32 {
            return if (s.from_val != '#' and s.to_val != '#') 1 else null;
        }
    }.f;

    const start: Coord = .{ .row = 0, .col = 0 };
    const end: Coord = .{ .row = 2, .col = 3 };
    const wall: Coord = .{ .row = 1, .col = 1 };

    // 4-way shortest path around walls: S(0,0) -> E(2,3) is 5 steps.
    var fw4 = try grid.floydWarshall(u32, testing.allocator, {}, stepWeight);
    defer fw4.deinit();

    try testing.expectEqual(@as(u32, 0), try fw4.distanceBetween(start, start));
    try testing.expectEqual(@as(u32, 5), try fw4.distanceBetween(start, end));
    try testing.expectEqual(@as(u32, 5), try fw4.distanceBetween(end, start));
    try testing.expect(try fw4.hasPath(start, end));
    try testing.expect(!try fw4.hasPath(start, wall));
    try testing.expectEqual(FloydWarshall(u32).Inf, try fw4.distanceBetween(start, wall));

    // 8-way shortest path steps diagonally past the walls in 3 steps.
    grid.connectivity = .eight;
    var fw8 = try grid.floydWarshall(u32, testing.allocator, {}, stepWeight);
    defer fw8.deinit();
    try testing.expectEqual(@as(u32, 3), try fw8.distanceBetween(start, end));

    // Null weightFn gives unit weight to every adjacent step (Manhattan distance on 4-way grid).
    grid.connectivity = .four;
    var fw_all = try grid.floydWarshall(u32, testing.allocator, {}, null);
    defer fw_all.deinit();
    try testing.expectEqual(@as(u32, 5), try fw_all.distanceBetween(start, end));
    try testing.expectEqual(@as(u32, 2), try fw_all.distanceBetween(start, wall));
}

test "Grid2D floydWarshall with directed terrain weights and floats" {
    // 1 9 1
    // 1 9 1
    // 1 1 1
    var grid = try Grid2D(u8).fromString(testing.allocator, "191\n191\n111");
    defer grid.deinit();

    // Cost of entering a cell equals its digit; stepping from '9' to '1' is forbidden.
    const Ctx = struct {
        scale: f32,
        fn weight(self: *const @This(), s: Grid2D(u8).Step) ?f32 {
            if (s.from_val == '9' and s.to_val == '1') return null;
            return @as(f32, @floatFromInt(s.to_val - '0')) * self.scale;
        }
    };

    const ctx = Ctx{ .scale = 0.5 };
    var fw = try grid.floydWarshall(f32, testing.allocator, &ctx, Ctx.weight);
    defer fw.deinit();

    const tl: Coord = .{ .row = 0, .col = 0 };
    const tr: Coord = .{ .row = 0, .col = 2 };
    const mid: Coord = .{ .row = 0, .col = 1 };

    // Going around the bottom: 6 steps of cost 1 * 0.5 = 3.0 (cheaper than cutting through '9').
    try testing.expectApproxEqAbs(@as(f32, 3.0), try fw.distanceBetween(tl, tr), 1e-6);
    // Can step into '9' (cost 4.5), but cannot leave '9' to a '1' cell (directed).
    try testing.expectApproxEqAbs(@as(f32, 4.5), try fw.distanceBetween(tl, mid), 1e-6);
    try testing.expectEqual(FloydWarshall(f32).Inf, try fw.distanceBetween(mid, tl));
    try testing.expect(!try fw.hasPath(mid, tl));
}

test "grid FloydWarshall standalone, portals, and recomputation without leaking" {
    try testing.expectError(error.InvalidDimensions, FloydWarshall(i32).init(testing.allocator, 0, 3));
    try testing.expectError(error.InvalidDimensions, FloydWarshall(i32).init(testing.allocator, 3, 0));

    var grid = try Grid2D(u8).fromString(testing.allocator, ".#.\n.#.\n");
    defer grid.deinit();

    const stepWeight = struct {
        fn f(_: void, s: Grid2D(u8).Step) ?i32 {
            return if (s.from_val != '#' and s.to_val != '#') 1 else null;
        }
    }.f;

    var fw = try grid.floydWarshall(i32, testing.allocator, {}, stepWeight);
    defer fw.deinit();

    const left_top: Coord = .{ .row = 0, .col = 0 };
    const left_bot: Coord = .{ .row = 1, .col = 0 };
    const right_top: Coord = .{ .row = 0, .col = 2 };
    const right_bot: Coord = .{ .row = 1, .col = 2 };

    // Initially disconnected across the wall column.
    try testing.expect(fw.hasEdge(left_top, left_bot));
    try testing.expect(!fw.hasEdge(left_top, right_top));
    try testing.expect(!try fw.hasPath(left_top, right_bot));

    // Add a portal shortcut after running; cache invalidates and recomputes cleanly.
    try fw.addUndirectedEdge(left_top, right_top, 2);
    try testing.expect(fw.hasEdge(left_top, right_top));
    try testing.expectEqual(@as(i32, 3), try fw.distanceBetween(left_top, right_bot));
    try testing.expectEqual(@as(i32, 4), try fw.distanceBetween(left_bot, right_bot));

    // Remove the portal and verify disconnection is restored.
    try fw.removeUndirectedEdge(left_top, right_top);
    try testing.expect(!fw.hasEdge(left_top, right_top));
    try testing.expect(!try fw.hasPath(left_top, right_bot));
}

test "Grid2D Step.dir reports the step direction in bfs, dfs and floydWarshall" {
    var grid = try Grid2D(u8).initDefault(testing.allocator, 2, 3, '.');
    defer grid.deinit();

    // Only allow moving right or down using `step.dir`.
    const OneWay = struct {
        visited: usize = 0,

        fn canStep(_: *@This(), s: Grid2D(u8).Step) bool {
            const expected_to = switch (s.dir) {
                .right => Coord{ .row = s.from.row, .col = s.from.col + 1 },
                .down => Coord{ .row = s.from.row + 1, .col = s.from.col },
                else => return false,
            };
            return s.to.row == expected_to.row and s.to.col == expected_to.col;
        }

        fn visit(self: *@This(), _: Grid2D(u8).Visit) Action {
            self.visited += 1;
            return .@"continue";
        }
    };

    // From (0,0), all 6 cells are reachable moving only right/down; from (1,2), only itself.
    var bfs_from_tl = OneWay{};
    try grid.bfs(testing.allocator, .{ .row = 0, .col = 0 }, &bfs_from_tl, OneWay.canStep, OneWay.visit);
    try testing.expectEqual(@as(usize, 6), bfs_from_tl.visited);

    var bfs_from_br = OneWay{};
    try grid.bfs(testing.allocator, .{ .row = 1, .col = 2 }, &bfs_from_br, OneWay.canStep, OneWay.visit);
    try testing.expectEqual(@as(usize, 1), bfs_from_br.visited);

    var dfs_from_tl = OneWay{};
    try grid.dfs(testing.allocator, .{ .row = 0, .col = 0 }, &dfs_from_tl, OneWay.canStep, OneWay.visit);
    try testing.expectEqual(@as(usize, 6), dfs_from_tl.visited);

    var dfs_from_br = OneWay{};
    try grid.dfs(testing.allocator, .{ .row = 1, .col = 2 }, &dfs_from_br, OneWay.canStep, OneWay.visit);
    try testing.expectEqual(@as(usize, 1), dfs_from_br.visited);

    // In floydWarshall, weight right=1, down=2, left/up impassable.
    var fw = try grid.floydWarshall(u32, testing.allocator, {}, struct {
        fn weight(_: void, s: Grid2D(u8).Step) ?u32 {
            return switch (s.dir) {
                .right => 1,
                .down => 2,
                else => null,
            };
        }
    }.weight);
    defer fw.deinit();

    try testing.expectEqual(@as(u32, 4), try fw.distanceBetween(.{ .row = 0, .col = 0 }, .{ .row = 1, .col = 2 }));
    try testing.expect(!try fw.hasPath(.{ .row = 1, .col = 2 }, .{ .row = 0, .col = 0 }));
}
