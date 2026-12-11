const std = @import("std");
const lib = @import("lib");
const grid = lib.graph.grid;
const min_heap = lib.ds.min_heap;

var buf: [2048]u8 = undefined;

const max_world_rows: usize = 50;
const max_world_cols: usize = 100;
const max_robot: usize = 12;

const Coord = grid.Coord;
const Direction = grid.Direction;
const Tile = enum(u2) {
    crystal,
    floor,
    shelter,
};
const TileGrid = grid.Grid2D(Tile);
const World = struct {
    tiles: [max_world_rows][max_world_cols]Tile,
    robots: [max_robot]Coord,
    num_robots: u8,
    shelters: [max_robot]Coord,
    num_shelters: u8,
    rows: u8,
    cols: u8,
};

const DistToShelter = struct {
    const Self = @This();
    dist_to_shelter: u16,

    fn canStepFn(_: *Self, step: TileGrid.Step) bool {
        return step.to_val == .floor or step.to_val == .shelter;
    }

    fn visitFn(self: *Self, visit: TileGrid.Visit) grid.Action {
        if (visit.value == .shelter) {
            self.dist_to_shelter = @intCast(visit.depth);
            return .stop;
        }
        return .@"continue";
    }
};

fn parseWorld(input: []const u8) World {
    var w: World = undefined;
    w.robots = @splat(.{ .row = 0, .col = 0 });
    w.shelters = @splat(.{ .row = 0, .col = 0 });
    w.num_robots = 0;
    w.num_shelters = 0;

    var lit = std.mem.splitScalar(u8, input, '\n');
    var row: u8 = 0;
    while (lit.next()) |line| {
        if (line.len == 0) continue;
        var col: u8 = 0;
        for (line) |c| {
            switch (c) {
                'S' => {
                    w.tiles[row][col] = .shelter;
                    w.shelters[w.num_shelters] = .{ .row = row, .col = col };
                    w.num_shelters += 1;
                },
                '@' => {
                    w.tiles[row][col] = .floor;
                    w.robots[w.num_robots] = .{ .row = row, .col = col };
                    w.num_robots += 1;
                },
                '.' => {
                    w.tiles[row][col] = .floor;
                },
                else => {
                    w.tiles[row][col] = .crystal;
                },
            }
            col += 1;
        }
        w.cols = col;
        row += 1;
    }
    w.rows = row;

    std.debug.assert(w.num_robots == w.num_shelters);

    return w;
}

fn solve1(gpa: std.mem.Allocator, world: World) !u16 {
    var g = try TileGrid.init(gpa, world.rows, world.cols);
    defer g.deinit();

    for (0..world.rows) |r| {
        @memcpy(g.data[r * g.cols .. (r + 1) * g.cols], world.tiles[r][0..g.cols]);
    }

    var total: u16 = 0;
    for (0..world.num_robots) |ri| {
        var recorder = DistToShelter{
            .dist_to_shelter = 0,
        };
        const start = world.robots[ri];
        try g.bfs(gpa, start, &recorder, DistToShelter.canStepFn, DistToShelter.visitFn);
        total += recorder.dist_to_shelter;
    }
    return total;
}

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var total: usize = 1;
    var lit = std.mem.splitSequence(u8, input, "\n\n");
    while (lit.next()) |worldstr| {
        const w = parseWorld(worldstr);
        total *= try solve1(gpa, w);
    }

    return std.fmt.bufPrint(&buf, "{d}", .{total}) catch "error";
}

const DistFrom = struct {
    const Self = @This();
    dist: [max_world_rows][max_world_cols]?u16,

    fn canStepFn(_: *Self, step: TileGrid.Step) bool {
        return step.to_val == .floor or step.to_val == .shelter;
    }

    fn visitFn(self: *Self, v: TileGrid.Visit) grid.Action {
        const p = v.pos;
        const d: u16 = @intCast(v.depth);
        if (self.dist[p.row][p.col]) |prev| {
            self.dist[p.row][p.col] = @min(prev, d);
        } else {
            self.dist[p.row][p.col] = d;
        }
        return .@"continue";
    }
};

const CostCoords = struct {
    pos: [max_robot]Coord,
    dist: u16,
    depth: u16,

    fn compare(_: void, a: CostCoords, b: CostCoords) bool {
        const aa = a.dist + a.depth;
        const bb = b.dist + b.depth;
        if (aa == bb) return a.depth < b.depth;
        return aa < bb;
    }
};

fn getInitialCostCoords(world: World, robot_pos: [max_robot]Coord, dist_to_shelter: *const DistFrom) CostCoords {
    var cost = CostCoords{
        .pos = @splat(.{ .row = 0, .col = 0 }),
        .dist = 0,
        .depth = 0,
    };
    for (0..world.num_robots) |ri| {
        const pos = robot_pos[ri];
        cost.dist = @max(cost.dist, dist_to_shelter.dist[pos.row][pos.col].?);
        cost.pos[ri] = pos;
    }
    return cost;
}

fn solve2(gpa: std.mem.Allocator, world: World) !u16 {
    // Here, I think that a simple BFS on all possible broadcast would not be feasible
    // for larger inputs. So it would make sense to use a a min heap to keep the closest
    // solution (maybe a summed distance of all robots?), and explore from there?
    // A kind of Dijsktra / A*.

    var g = try TileGrid.init(gpa, world.rows, world.cols);
    defer g.deinit();

    for (0..world.rows) |r| {
        @memcpy(g.data[r * g.cols .. (r + 1) * g.cols], world.tiles[r][0..g.cols]);
    }

    var dist_to_shelter = DistFrom{
        .dist = @splat(@splat(null)),
    };
    for (0..world.num_shelters) |si| {
        try g.bfs(gpa, world.shelters[si], &dist_to_shelter, DistFrom.canStepFn, DistFrom.visitFn);
    }

    var visited = std.AutoHashMap([max_robot]Coord, u16).init(gpa);
    defer visited.deinit();

    var queue = min_heap.MinHeap(CostCoords, CostCoords.compare).init(gpa, {});
    defer queue.deinit();

    const initial = getInitialCostCoords(world, world.robots, &dist_to_shelter);
    try queue.push(initial);
    try visited.put(initial.pos, initial.depth);

    while (queue.pop()) |item| {
        if (visited.get(item.pos)) |best_depth| {
            if (item.depth > best_depth) continue;
        }

        var all_on_shelter: bool = true;
        for (0..world.num_robots) |ri| {
            const rpos = item.pos[ri];
            const is_on_shelter = g.get(rpos) == .shelter;
            all_on_shelter &= is_on_shelter;
        }
        if (all_on_shelter) {
            return item.depth;
        }

        for (Direction.cardinal) |d| {
            var next_cost = CostCoords{
                .dist = 0,
                .pos = @splat(.{ .row = 0, .col = 0 }),
                .depth = item.depth + 1,
            };
            for (0..world.num_robots) |ri| {
                const pos = item.pos[ri];
                const npos = g.step(pos, d);
                if (npos) |new_pos| {
                    const tile = g.get(new_pos);
                    const can_step = tile == .floor or tile == .shelter;
                    if (can_step) {
                        // Can move
                        next_cost.pos[ri] = new_pos;
                        next_cost.dist = @max(next_cost.dist, dist_to_shelter.dist[new_pos.row][new_pos.col].?);
                    } else {
                        // Cannot move, stay there
                        next_cost.pos[ri] = pos;
                        next_cost.dist = @max(next_cost.dist, dist_to_shelter.dist[pos.row][pos.col].?);
                    }
                } else {
                    // Out of bound, stay there
                    next_cost.pos[ri] = pos;
                    next_cost.dist = @max(next_cost.dist, dist_to_shelter.dist[pos.row][pos.col].?);
                }
            }
            const entry = try visited.getOrPut(next_cost.pos);
            if (entry.found_existing and entry.value_ptr.* <= next_cost.depth) continue;
            entry.value_ptr.* = next_cost.depth;
            try queue.push(next_cost);
        }
    }

    return error.NoSolution;
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var total: usize = 1;
    var lit = std.mem.splitSequence(u8, input, "\n\n");
    while (lit.next()) |worldstr| {
        const w = parseWorld(worldstr);
        total *= try solve2(gpa, w);
    }

    return std.fmt.bufPrint(&buf, "{d}", .{total}) catch "error";
}
