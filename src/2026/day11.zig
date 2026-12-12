const std = @import("std");

var buf: [2048]u8 = undefined;

const max_instruction: usize = 154 * 2;
const starting_acc: i64 = 2026;
const max_ranges: usize = 150_000;

const Range = struct {
    lo: i64,
    hi: i64,

    fn lessThanByLow(_: void, lhs: Range, rhs: Range) bool {
        if (lhs.lo == rhs.lo) return lhs.hi < rhs.hi;
        return lhs.lo < rhs.lo;
    }

    fn count(self: Range) usize {
        return @abs(self.hi - self.lo) + 1;
    }

    fn valid(self: Range) bool {
        return self.lo <= self.hi;
    }

    fn add(self: Range, x: i64) Range {
        return .{
            .lo = self.lo + x,
            .hi = self.hi + x,
        };
    }

    fn reflect(self: Range) Range {
        return .{
            .lo = -self.hi,
            .hi = -self.lo,
        };
    }
};
const Computer = struct {
    acc: i64,
    program: Program,
};
const ReverseComputer = struct {
    ranges: []Range,
    next_ranges: []Range,
    num_ranges: usize,
    program: Program,

    fn compact(self: *ReverseComputer) void {
        std.mem.sort(Range, self.ranges[0..self.num_ranges], {}, Range.lessThanByLow);
        if (self.num_ranges > 1) {
            var write: usize = 0;
            for (self.ranges[1..self.num_ranges]) |r| {
                if (r.lo <= self.ranges[write].hi + 1) {
                    self.ranges[write].hi = @max(self.ranges[write].hi, r.hi);
                } else {
                    write += 1;
                    self.ranges[write] = r;
                }
            }
            self.num_ranges = write + 1;
        }
    }
};
const Expr = union(enum) {
    num: i64,
    acc,

    fn resolve(self: Expr, computer: *const Computer) i64 {
        return switch (self) {
            .num => |n| n,
            .acc => computer.acc,
        };
    }

    fn resolveNoAcc(self: Expr) i64 {
        return switch (self) {
            .num => |n| n,
            .acc => unreachable,
        };
    }
};
const Instruction = union(enum) {
    add: struct { left: Expr, right: Expr },
    sub: struct { left: Expr, right: Expr },
    cond: struct { lt: Expr, gt: Expr, op_id: usize },

    fn apply(self: Instruction, computer: *Computer) void {
        switch (self) {
            .add => |p| {
                const a = p.left.resolve(computer);
                const b = p.right.resolve(computer);
                computer.acc = a + b;
            },
            .sub => |p| {
                const a = p.left.resolve(computer);
                const b = p.right.resolve(computer);
                computer.acc = a - b;
            },
            .cond => |p| {
                const lt = p.lt.resolve(computer);
                const gt = p.gt.resolve(computer);
                if (lt < gt) {
                    const op = computer.program.instructions[p.op_id];
                    op.apply(computer);
                }
            },
        }
    }

    fn rev(self: Instruction, r: Range) Range {
        switch (self) {
            .add => |p| {
                if (p.left == .acc) {
                    // acc[i] = acc[i'] + right
                    // acc[i'] = acc - right
                    return r.add(-p.right.num);
                } else {
                    // acc[i] = left + acc[i']
                    // acc[i'] = acc[i] - left
                    return r.add(-p.left.num);
                }
            },
            .sub => |p| {
                if (p.left == .acc) {
                    // acc[i] = acc[i'] - right
                    // acc[i'] = acc[i] + right
                    return r.add(p.right.num);
                } else {
                    // acc[i] = left - acc[i']
                    // acc[i'] = left - acc[i]
                    return r.reflect().add(p.left.num);
                }
            },
            .cond => {
                unreachable;
            },
        }
    }

    fn reverse(self: Instruction, computer: *ReverseComputer) !void {
        var next_num: usize = 0;
        switch (self) {
            .add, .sub => {
                for (0..computer.num_ranges) |ia| {
                    computer.next_ranges[next_num] = self.rev(computer.ranges[ia]);
                    next_num += 1;
                }
            },
            .cond => |p| {
                // Two possibilities: Either we reverse or we don't.
                // We have to check if each case is consistent with the conditional
                // Here, I normalized all cond to `<` so we need to check where was the acc in the comparison
                for (0..computer.num_ranges) |ri| {
                    const range = computer.ranges[ri];
                    const stm = computer.program.instructions[p.op_id];
                    var no_op = range;
                    var op = stm.rev(range);
                    if (p.lt == .acc) {
                        // Here the condition is acc < gt
                        // no_op needs acc >= gt    , so acc at least gt
                        // op    needs acc <= gt - 1, so acc at most gt - 1
                        const gt = p.gt.resolveNoAcc();
                        no_op = .{
                            .lo = @max(no_op.lo, gt),
                            .hi = no_op.hi,
                        };
                        op = .{
                            .lo = op.lo,
                            .hi = @min(op.hi, gt - 1),
                        };
                    } else {
                        // Here the condition is lt < acc
                        // no_op needs acc <= lt    , so acc is at most lt
                        // op    needs acc >= lt + 1, so acc is at least lt + 1
                        const lt = p.lt.resolveNoAcc();
                        no_op = .{
                            .lo = no_op.lo,
                            .hi = @min(no_op.hi, lt),
                        };
                        op = .{
                            .lo = @max(op.lo, lt + 1),
                            .hi = op.hi,
                        };
                    }
                    if (no_op.valid()) {
                        computer.next_ranges[next_num] = no_op;
                        next_num += 1;
                    }
                    if (op.valid()) {
                        computer.next_ranges[next_num] = op;
                        next_num += 1;
                    }
                }
            },
        }
        computer.num_ranges = next_num;
        std.mem.swap([]Range, &computer.ranges, &computer.next_ranges);
    }
};
const Program = struct {
    instructions: [max_instruction]Instruction,
    num_instructions: usize,
    to_run: [max_instruction]usize,
    num_to_run: usize,
};

fn parseExpr(input: []const u8) !Expr {
    if (std.mem.eql(u8, input, "acc")) {
        return .acc;
    }
    const v = try std.fmt.parseInt(i64, input, 10);
    return .{ .num = v };
}

fn parseProgram(input: []const u8) !Program {
    var instructions: [max_instruction]Instruction = undefined;
    var to_run: [max_instruction]usize = undefined;

    var num_instructions: usize = 0;
    var num_to_run: usize = 0;
    var lit = std.mem.splitScalar(u8, input, '\n');
    while (lit.next()) |line| {
        if (line.len == 0) continue;

        var tit = std.mem.splitScalar(u8, line, ' ');
        _ = tit.next(); // acc
        _ = tit.next(); // =
        const e1_str = tit.next().?; // Expr 1
        const op_chr = tit.next().?[0]; // operator (+ or -)
        const e2_str = tit.next().?; // Expr 2

        const e1 = try parseExpr(e1_str);
        const e2 = try parseExpr(e2_str);
        const stm: Instruction = switch (op_chr) {
            '+' => .{ .add = .{ .left = e1, .right = e2 } },
            '-' => .{ .sub = .{ .left = e1, .right = e2 } },
            else => return error.InvalidInput,
        };
        instructions[num_instructions] = stm;
        num_instructions += 1;

        if (tit.next()) |_| {
            // This is an if statement
            const left_str = tit.next().?; // Left expr
            const cmp_chr = tit.next().?[0]; // < or >
            const right_str = tit.next().?; // Right expr

            const left = try parseExpr(left_str);
            const right = try parseExpr(right_str);

            const ifstm: Instruction = switch (cmp_chr) {
                '<' => .{ .cond = .{ .lt = left, .gt = right, .op_id = num_instructions - 1 } },
                '>' => .{ .cond = .{ .lt = right, .gt = left, .op_id = num_instructions - 1 } },
                else => return error.InvalidInput,
            };
            instructions[num_instructions] = ifstm;
            num_instructions += 1;
            to_run[num_to_run] = num_instructions - 1;
            num_to_run += 1;
        } else {
            // Not an if, just run stm
            to_run[num_to_run] = num_instructions - 1;
            num_to_run += 1;
        }
    }

    return .{
        .instructions = instructions,
        .num_instructions = num_instructions,
        .to_run = to_run,
        .num_to_run = num_to_run,
    };
}

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    _ = gpa;

    const program = try parseProgram(input);
    var computer = Computer{
        .acc = starting_acc,
        .program = program,
    };
    for (0..computer.program.num_to_run) |i| {
        const stm_id = computer.program.to_run[i];
        const stm = computer.program.instructions[stm_id];
        stm.apply(&computer);
    }

    return std.fmt.bufPrint(&buf, "{d}", .{computer.acc}) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    const program = try parseProgram(input);

    const r1 = try gpa.alloc(Range, max_ranges);
    defer gpa.free(r1);
    const r2 = try gpa.alloc(Range, max_ranges);
    defer gpa.free(r2);
    
    var computer = ReverseComputer{
        .ranges = r1,
        .next_ranges = r2,
        .num_ranges = 0,
        .program = program,
    };
    computer.ranges[0] = .{ .lo = starting_acc, .hi = starting_acc };
    computer.num_ranges = 1;

    for (0..computer.program.num_to_run) |i| {
        const ii = computer.program.num_to_run - 1 - i;
        const stm_id = computer.program.to_run[ii];
        const stm = computer.program.instructions[stm_id];
        try stm.reverse(&computer);
        computer.compact();
    }

    // Here, simply trying each number to find which give 2026 is unfeasible.
    // Instead, we can work backwards and work in ranges whenever there is an if.
    var total: usize = 0;
    for (0..computer.num_ranges) |i| {
        total += computer.ranges[i].count();
    }

    return std.fmt.bufPrint(&buf, "{d}", .{total}) catch "error";
}
