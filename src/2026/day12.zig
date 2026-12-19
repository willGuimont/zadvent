const std = @import("std");
const lib = @import("lib");
const grid = lib.graph.grid;
const adjacency = lib.graph.adjacency;

var buf: [2048]u8 = undefined;

const max_size: usize = 19;
const max_num_recursion: usize = 8;

const Coord = grid.Coord;
const Direction = grid.Direction;
const Tile = enum(u1) {
    floor,
    wall,
};
const RecGrid = grid.Grid2D(u8);
const MunGrid = grid.Grid2D(Tile);
const Room = struct {
    name: u8,
    recursive: RecGrid,
    mundane: MunGrid,
    traversals: [max_num_recursion + 1]Traversal,

    fn deinit(self: *Room) void {
        self.recursive.deinit();
        self.mundane.deinit();
    }
};

const Traversal = struct {
    left_top: usize,
    top_right: usize,
    right_bottom: usize,
    bottom_left: usize,
    top_bottom: usize,
    left_right: usize,
};

fn parseTile(_: void, _: Coord, char: u8) !Tile {
    return switch (char) {
        '.' => .floor,
        '#' => .wall,
        else => error.InvalidTile,
    };
}

fn parseRoom(gpa: std.mem.Allocator, input: []const u8) !Room {
    var lit = std.mem.splitSequence(u8, input, "\n\n");
    const name = lit.next().?[6];
    const recstr = lit.next().?;
    const munstr = lit.next().?;

    return .{
        .name = name,
        .recursive = try RecGrid.fromString(gpa, recstr),
        .mundane = try MunGrid.parseFromString(gpa, munstr, {}, parseTile),
    };
}

const RoomGraph = adjacency.ArrayAdjacencyList(u64);

fn graphFromRoom(gpa: std.mem.Allocator, room: Room) !RoomGraph {
    const n = room.mundane.rows;
    const g = try RoomGraph.init(gpa, 2 * n * (n + 1));
}

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    // As usual for the last puzzle, the general problem to solve is very hard
    // (here, to expand 8 times, then find a shortest path in a very large maze).
    // Here, the input has a major simplification, each recursive room only have 4 doors,
    // one north, south, east and west.
    // So we can simply start from the mundane room and find the cost of the 6 possible traversal paths
    // horizontal, vertical, and the 4 adjacents turns.
    //
    // Here, the simpler solution seems to build a graph where nodes are the points in between rooms,
    // So each room is a subgraph with 6 edges with each pair-wise distances
    // So the graph would look like (n = 3)
    //
    //   x   x   x    n
    // x 1 x 2 x 3 x  n + 1
    //   x   x   x    n
    // x 1 x 2 x 3 x  n + 1
    //   x   x   x    n
    // x 1 x 2 x 3 x  n + 1
    //   x   x   x    n
    //
    // So there are (n+1) lines of n and n lines of (n+1)
    // total of 2n(n+1) nodes
    //
    // We have k rooms that are n by n.
    // Let's define a level as L0 (for mundane), L1 (for the rooms made of mundane rooms), L2 (for rooms made of rooms made of mundane rooms)
    // , ..., L8 (the last level of expansion).
    // Level 0: mundane layout of each room. We can find the distance between each sides
    //          using a simple Floyd-Warshall. We need to generate a per-room distance for the 6 possible traversals
    // Level n: Each for each cell in the recursive room, use Level (n - 1)'s 6 possible traversals to build a
    //          graph and solve a shortest path for each possible traversal

    var rooms = std.AutoHashMap(u8, Room).init(gpa);
    defer {
        var vit = rooms.valueIterator();
        while (vit.next()) |r| {
            r.deinit();
        }
        rooms.deinit();
    }

    var lit = std.mem.splitSequence(u8, input, "\n\n\n");
    while (lit.next()) |roomstr| {
        const room = try parseRoom(gpa, roomstr);
        try rooms.put(room.name, room);
    }

    return std.fmt.bufPrint(&buf, "{d}", .{0}) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    _ = gpa;
    _ = input;

    return std.fmt.bufPrint(&buf, "No part 2 today ;)", .{}) catch "error";
}
