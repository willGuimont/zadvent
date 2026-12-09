const std = @import("std");

var buf: [2048]u8 = undefined;
const max_seed_len: usize = 8;

fn last_step_of(pos: usize, seed_len: usize) usize {
    // For step n, len(n) = n(n + 1) / 2 + S
    // Largest n with len(n) <= pos:
    // n(n + 1) / 2 <= pos - S  <=>  (2n + 1)^2 <= 1 + 8(pos - S)
    // n = floor((sqrt(1 + 8(pos - S)) - 1) / 2)
    return (std.math.sqrt(1 + 8 * (pos - seed_len)) - 1) / 2;
}

fn step_to_pos(step: usize, seed_len: usize) usize {
    return @divExact(step * (step + 1), 2) + seed_len;
}

fn pos_in_seed(pos: usize, seed_len: usize) usize {
    if (pos < seed_len) return pos;

    const last_step = last_step_of(pos, seed_len);
    const start_pos = step_to_pos(last_step, seed_len);

    const delta = pos - start_pos;
    const new_pos = last_step + (last_step - delta);

    return pos_in_seed(new_pos, seed_len);
}

const Params = struct {
    seed: []const u8,
    pass_start: usize,
    pass_length: usize,
};

fn parseParams(input: []const u8) !Params {
    var lit = std.mem.splitScalar(u8, input, '\n');
    const seed_line = lit.next().?;
    const start_line = lit.next().?;
    const len_line = lit.next().?;

    return .{
        .seed = seed_line["Seed: ".len..],
        .pass_start = try std.fmt.parseUnsigned(usize, start_line["Password start: ".len..], 10),
        .pass_length = try std.fmt.parseUnsigned(usize, len_line["Password length: ".len..], 10),
    };
}

pub fn part1(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;

    const params = try parseParams(input);
    const seed = params.seed;
    const pass_start = params.pass_start;
    const pass_length = params.pass_length;
    const max_len = pass_start + pass_length;

    var buffer: []u8 = try gpa.alloc(u8, max_len);
    defer gpa.free(buffer);

    @memset(buffer[seed.len..], 0);
    @memcpy(buffer[0..seed.len], seed);
    var buffer_len: usize = seed.len;

    var step: usize = 1;
    while (true) : (step += 1) {
        const i = step - 1;
        const sub = buffer[i .. 2 * step - 1];

        for (0..sub.len) |j| {
            if (buffer_len + j >= buffer.len) break;
            buffer[buffer_len + j] = sub[sub.len - j - 1];
        }

        buffer_len += step;
        if (buffer_len >= max_len) {
            break;
        }
    }

    return std.fmt.bufPrint(&buf, "{s}", .{buffer[pass_start - 1 .. pass_start + pass_length - 1]}) catch "error";
}

pub fn part2(io: std.Io, gpa: std.mem.Allocator, input: []const u8) ![]const u8 {
    _ = io;
    _ = gpa;

    const params = try parseParams(input);
    const seed = params.seed;
    const offset: usize = 100000000000000;
    const pass_start: usize = params.pass_start + offset - 1;
    const pass_length = params.pass_length;

    // Unexpectively, the naive solution from part 1 won't work here
    // So instead of saving the full buffer, we can only compute the parts needed to generate the password window
    // Let's explore the example with seed `abcde`, with len S = 5
    // At step N=1, we get S + 1
    // At step N=2, we get S + 1 + 2
    // At step N=3, we get S + 1 + 2 + 3
    // At step N=n, we get S + 1 + 2 + ... + n
    // So len(n) = S + sum_{k=0}^n = 0 + 1 + ... + n = S + n(n + 1) / 2
    //
    // For the answer, we need the range [100000000000060, 100000000000060 + 8]
    // len(n) = 100000000000068
    // n(n + 1) / 2 = 100000000000068 - S = 100000000000063
    // n^2 + n = 2 * 100000000000063
    // n = (-1 + sqrt(1 - 4 * (2 * 100000000000063))) / 2
    // num of steps ceil(n) = 14142136 to get the range [100000000000060, 100000000000060 + 8]
    // Since everything is deterministic, we can do the computations for the 8 required char and find their respective indices back in the seed
    // So we only need to find the original pos in the seed of positions [100000000000060, 100000000000060 + 8]

    for (0..pass_length) |pi| {
        buf[pi] = seed[pos_in_seed(pass_start + pi, seed.len)];
    }

    return buf[0..pass_length];
}
