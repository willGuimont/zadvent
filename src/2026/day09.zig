const std = @import("std");
pub const DSU = @import("lib").ds.dsu.DSU;

var buf: [2048]u8 = undefined;
const max_size: usize = 140;

const Delta = struct { dr: i8, dc: i8 };
const Direction = enum(u2) {
    north,
    east,
    south,
    west,

    fn delta(self: Direction) Delta {
        return switch (self) {
            .north => .{ .dr = -1, .dc = 0 },
            .east => .{ .dr = 0, .dc = 1 },
            .south => .{ .dr = 1, .dc = 0 },
            .west => .{ .dr = 0, .dc = -1 },
        };
    }

    fn opposite(self: Direction) Direction {
        return switch (self) {
            .north => .south,
            .east => .west,
            .south => .north,
            .west => .east,
        };
    }
};
const DirectionSet = std.EnumSet(Direction);
const Trace = union(enum) {
    obstruction,
    damaged,
    trace: DirectionSet,

    fn toChar(self: Trace) u8 {
        return switch (self) {
            .obstruction => '#',
            .damaged => '.',
            .trace => |dirs| switch (dirs.bits.mask) {
                0b0101 => '|', // north, south
                0b1010 => '-', // east, west
                0b0110 => 'F', // east, south
                0b1100 => '7', // west, south
                0b0011 => 'L', // north, east
                0b1001 => 'J', // north, west
                else => '?', // invalid or partial direction count
            },
        };
    }

    fn toBeautifulStr(self: Trace) []const u8 {
        return switch (self) {
            .obstruction => "█",
            .damaged => "·",
            .trace => |dirs| switch (dirs.bits.mask) {
                0b0101 => "│", // |
                0b1010 => "─", // -
                0b0110 => "┌", // F
                0b1100 => "┐", // 7
                0b0011 => "└", // L
                0b1001 => "┘", // J
                else => "?", // invalid or partial direction count
            },
        };
    }

    fn toCost(self: Trace) usize {
        return switch (self) {
            .obstruction => 0,
            .damaged => 0,
            .trace => |dirs| switch (dirs.bits.mask) {
                0b0101 => 2, // |
                0b1010 => 3, // -
                0b0110 => 5, // F
                0b1100 => 7, // 7
                0b0011 => 11, // L
                0b1001 => 13, // J
                else => 0, // invalid or partial direction count
            },
        };
    }
};
const Position = struct {
    x: u8,
    y: u8,
};

fn printBoard(pcb: *const [max_size][max_size]Trace, size: usize) void {
    for (0..size) |r| {
        for (0..size) |c| {
            std.debug.print("{s}", .{pcb[r][c].toBeautifulStr()});
        }
        std.debug.print("\n", .{});
    }
    std.debug.print("\n", .{});
}

fn toId(x: usize, y: usize, size: usize) usize {
    return y * size + x;
}

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    _ = gpa;

    var pcb: [max_size][max_size]Trace = undefined;
    var lit = std.mem.splitScalar(u8, input, '\n');
    var irow: usize = 0;
    while (lit.next()) |line| {
        if (line.len == 0) continue;
        for (line, 0..) |c, icol| {
            const t: Trace = switch (c) {
                '.' => .damaged,
                '|' => .{ .trace = DirectionSet.initMany(&.{ .north, .south }) },
                '-' => .{ .trace = DirectionSet.initMany(&.{ .east, .west }) },
                'F' => .{ .trace = DirectionSet.initMany(&.{ .east, .south }) },
                '7' => .{ .trace = DirectionSet.initMany(&.{ .west, .south }) },
                'L' => .{ .trace = DirectionSet.initMany(&.{ .north, .east }) },
                'J' => .{ .trace = DirectionSet.initMany(&.{ .north, .west }) },
                else => .obstruction,
            };
            pcb[irow][icol] = t;
        }
        irow += 1;
    }

    // printBoard(&pcb, irow);

    while (true) {
        var had_change = false;

        for (0..irow) |x| {
            for (0..irow) |y| {
                const t = pcb[x][y];
                if (t != .damaged) continue;
                // To fill a damaged trace, it needs at two blocks
                // Non-connecting trace or board edge
                var blocked = DirectionSet.empty;
                var required = DirectionSet.empty;

                inline for (std.enums.values(Direction)) |dir| {
                    const d = dir.delta();
                    const nr = @as(isize, @intCast(x)) + d.dr;
                    const nc = @as(isize, @intCast(y)) + d.dc;

                    if (nr < 0 or nr >= irow or nc < 0 or nc >= irow) {
                        // Border
                        blocked.insert(dir);
                    } else {
                        const neighbor = pcb[@intCast(nr)][@intCast(nc)];
                        switch (neighbor) {
                            .obstruction => blocked.insert(dir),
                            .damaged => {},
                            .trace => |other_trace| {
                                const opdir = dir.opposite();
                                if (!other_trace.contains(opdir)) {
                                    blocked.insert(dir);
                                } else {
                                    required.insert(dir);
                                }
                            },
                        }
                    }
                }

                const block_conn = blocked.complement();
                const num_blocks = block_conn.count();
                if (num_blocks == 2) {
                    // Two blocks forces to use the other two (the complement)
                    pcb[x][y] = .{ .trace = block_conn };
                    had_change = true;
                }
                if (required.count() == 2) {
                    // Two required connections forces that tile there
                    pcb[x][y] = .{ .trace = required };
                    had_change = true;
                }
            }
        }
        // printBoard(&pcb, irow);
        if (!had_change) break;
    }

    // Compute cost
    var cost: usize = 0;
    for (0..irow) |x| {
        for (0..irow) |y| {
            const t = pcb[x][y];
            const c = t.toCost();
            const mult = 1 + x + 1000 * y;
            cost += c * mult;
        }
    }

    return std.fmt.bufPrint(&buf, "{d}", .{cost}) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    var pcb: [max_size][max_size]Trace = undefined;
    var lit = std.mem.splitScalar(u8, input, '\n');
    var irow: usize = 0;
    while (lit.next()) |line| {
        if (line.len == 0) continue;
        for (line, 0..) |c, icol| {
            const t: Trace = switch (c) {
                '.' => .damaged,
                '|' => .{ .trace = DirectionSet.initMany(&.{ .north, .south }) },
                '-' => .{ .trace = DirectionSet.initMany(&.{ .east, .west }) },
                'F' => .{ .trace = DirectionSet.initMany(&.{ .east, .south }) },
                '7' => .{ .trace = DirectionSet.initMany(&.{ .west, .south }) },
                'L' => .{ .trace = DirectionSet.initMany(&.{ .north, .east }) },
                'J' => .{ .trace = DirectionSet.initMany(&.{ .north, .west }) },
                else => .obstruction,
            };
            pcb[irow][icol] = t;
        }
        irow += 1;
    }

    // printBoard(&pcb, irow);
    // Here we also need to consider when we close loops.
    // Since it should be only one loop total, that means
    // that it will stay open until the very last trace.
    // We can use here a DSU to keep track of which "circuit"
    // each trace is part of.
    //
    // If we put a trace that would merge two traces from the same circuit,
    // that means we would be closing a loop. So we can simply check if putting a
    // trace closes a loop or not

    var circuits = try DSU.init(gpa, irow * irow);
    defer circuits.deinit();

    // Need a first pass to build circuits and count how many traces
    var total_traces: usize = 0;
    for (0..irow) |x| {
        for (0..irow) |y| {
            switch (pcb[x][y]) {
                .obstruction => {},
                .damaged => total_traces += 1,
                .trace => |dirs| {
                    total_traces += 1;
                    const id = toId(x, y, irow);
                    var dit = dirs.iterator();
                    while (dit.next()) |dir| {
                        const d = dir.delta();
                        const nx: usize = @intCast(@as(isize, @intCast(x)) + d.dr);
                        const ny: usize = @intCast(@as(isize, @intCast(y)) + d.dc);
                        _ = circuits.conj(id, toId(nx, ny, irow));
                    }
                },
            }
        }
    }

    while (true) {
        var had_change = false;

        for (0..irow) |x| {
            for (0..irow) |y| {
                const t = pcb[x][y];
                if (t != .damaged) continue;
                // To fill a damaged trace, it needs at two blocks
                // Non-connecting trace or board edge
                var blocked = DirectionSet.empty;
                var required = DirectionSet.empty;
                const current_id = toId(x, y, irow);

                inline for (std.enums.values(Direction)) |dir| {
                    const d = dir.delta();
                    const nr = @as(isize, @intCast(x)) + d.dr;
                    const nc = @as(isize, @intCast(y)) + d.dc;

                    if (nr < 0 or nr >= irow or nc < 0 or nc >= irow) {
                        // Border
                        blocked.insert(dir);
                    } else {
                        const nx: usize = @intCast(nr);
                        const ny: usize = @intCast(nc);
                        const neighbor = pcb[nx][ny];
                        switch (neighbor) {
                            .obstruction => blocked.insert(dir),
                            .damaged => {},
                            .trace => |other_trace| {
                                const opdir = dir.opposite();
                                if (!other_trace.contains(opdir)) {
                                    blocked.insert(dir);
                                } else {
                                    required.insert(dir);
                                    _ = circuits.conj(current_id, toId(nx, ny, irow));
                                }
                            },
                        }
                    }
                }

                const conns = blocked.complement();
                if (conns.count() == 2) {
                    // Two possible connexions, then add them
                    var dit = conns.iterator();
                    while (dit.next()) |dir| {
                        const d = dir.delta();
                        const nx: usize = @intCast(@as(isize, @intCast(x)) + d.dr);
                        const ny: usize = @intCast(@as(isize, @intCast(y)) + d.dc);
                        _ = circuits.conj(current_id, toId(nx, ny, irow));
                    }
                    pcb[x][y] = .{ .trace = conns };
                    had_change = true;
                } else if (required.count() == 2) {
                    // Circuits already fused while collecting `required`
                    pcb[x][y] = .{ .trace = required };
                    had_change = true;
                } else {
                    // Here, we need to test the remaining directions to see if they cause loops
                    // (by checking if we are connecting two traces from the same circuit).
                    // The remaining directions are ALL - blocked - required
                    // (or the complement of (blocked U required)).
                    // We can make the trace only if (required U possible (that cause no loop))
                    // contains two directions

                    var possible = required.unionWith(blocked).complement();
                    var it = possible.iterator();
                    const current_circuit = circuits.find(current_id);
                    while (it.next()) |dir| {
                        const d = dir.delta();
                        const nx: usize = @intCast(@as(isize, @intCast(x)) + d.dr);
                        const ny: usize = @intCast(@as(isize, @intCast(y)) + d.dc);
                        // Here it (nr, nc) is in bound since it is not in blocked
                        // The trace at (nx, ny) should be damaged no matter what
                        const other_circuit = circuits.find(toId(nx, ny, irow));
                        // The full loop should have componentSize of total_trace (total number of trace, size*size - obstructions)
                        if (current_circuit == other_circuit and circuits.componentSize(current_circuit) < total_traces) {
                            // Would cause a loop
                            possible.remove(dir);
                        }
                    }

                    const dir_union = possible.unionWith(required);
                    if (dir_union.count() == 2) {
                        var dit = dir_union.iterator();
                        while (dit.next()) |dir| {
                            const d = dir.delta();
                            const nx: usize = @intCast(@as(isize, @intCast(x)) + d.dr);
                            const ny: usize = @intCast(@as(isize, @intCast(y)) + d.dc);
                            _ = circuits.conj(current_id, toId(nx, ny, irow));
                        }
                        pcb[x][y] = .{ .trace = dir_union };
                        had_change = true;
                    }
                }
            }
        }
        // printBoard(&pcb, irow);
        if (!had_change) break;
    }

    // Compute cost
    var cost: usize = 0;
    for (0..irow) |x| {
        for (0..irow) |y| {
            const t = pcb[x][y];
            const c = t.toCost();
            const mult = 1 + x + 1000 * y;
            cost += c * mult;
        }
    }

    return std.fmt.bufPrint(&buf, "{d}", .{cost}) catch "error";
}
