const std = @import("std");
const testing = std.testing;
const Io = std.Io;

/// Generic worker pool built on `std.Io`.
///
/// Same contract as `thread_pool.ThreadPool`: runs `JobFn(ctx, index)` for
/// every `index` in `0..job_count`, but spawns workers through `Io.Group.async`
/// instead of `std.Thread`. How (and whether) work runs in parallel is decided
/// by the `Io` implementation: `Io.Threaded` runs workers on its thread pool,
/// a single-threaded `Io` runs them inline, one after the other.
///
/// Example usage:
///
/// const io_pool = @import("lib").io_pool;
/// const Ctx = struct {
///     lines: []const []const u8,
///     results: []usize,
/// };
///
/// fn job(c: *Ctx, i: usize) void {
///     c.results[i] = solveLine(c.lines[i]) catch unreachable;
/// }
///
/// var ctx = Ctx{ .lines = lines, .results = results };
/// const Pool = io_pool.IoPool(Ctx, job);
/// var pool = Pool.init(io, &ctx, lines.len);
/// try pool.run();
pub fn IoPool(comptime Ctx: type, comptime JobFn: fn (*Ctx, usize) void) type {
    return struct {
        const Self = @This();

        const Shared = struct {
            ctx: *Ctx,
            next_index: std.atomic.Value(usize),
            job_count: usize,

            fn worker(shared: *Shared) void {
                while (true) {
                    const i = shared.next_index.fetchAdd(1, .monotonic);
                    if (i >= shared.job_count) return;
                    JobFn(shared.ctx, i);
                }
            }
        };

        io: Io,
        ctx: *Ctx,
        job_count: usize,
        max_workers: ?usize,

        pub fn init(io: Io, ctx: *Ctx, job_count: usize) Self {
            return .{ .io = io, .ctx = ctx, .job_count = job_count, .max_workers = null };
        }

        pub fn initMaxWorkers(io: Io, ctx: *Ctx, job_count: usize, max_workers: usize) Self {
            return .{ .io = io, .ctx = ctx, .job_count = job_count, .max_workers = max_workers };
        }

        /// Blocks until every job has run.
        pub fn run(self: *Self) Io.Cancelable!void {
            if (self.job_count == 0) return;

            var shared: Shared = .{
                .ctx = self.ctx,
                .next_index = .init(0),
                .job_count = self.job_count,
            };

            const cpu_count = std.Thread.getCpuCount() catch 1;
            const limit = if (self.max_workers) |mw| @min(mw, cpu_count) else cpu_count;
            const worker_count = @max(1, @min(self.job_count, limit));

            var group: Io.Group = .init;
            errdefer group.cancel(self.io);
            for (0..worker_count) |_| group.async(self.io, Shared.worker, .{&shared});
            try group.await(self.io);
        }
    };
}

const TestCtx = struct { results: []usize };

fn job1(c: *TestCtx, index: usize) void {
    c.results[index] = index;
}

fn job2(c: *TestCtx, index: usize) void {
    // If a job runs twice or is skipped, the final check fails.
    c.results[index] += index + 1;
}

test "IoPool processes all jobs" {
    const job_count: usize = 64;
    const results = try testing.allocator.alloc(usize, job_count);
    defer testing.allocator.free(results);
    @memset(results, std.math.maxInt(usize));

    var ctx: TestCtx = .{ .results = results };
    var pool = IoPool(TestCtx, job1).init(testing.io, &ctx, job_count);
    try pool.run();

    for (results, 0..) |r, i| try testing.expectEqual(i, r);
}

test "IoPool respects max worker cap and runs each job once" {
    const job_count: usize = 32;
    const results = try testing.allocator.alloc(usize, job_count);
    defer testing.allocator.free(results);
    @memset(results, 0);

    var ctx: TestCtx = .{ .results = results };
    var pool = IoPool(TestCtx, job2).initMaxWorkers(testing.io, &ctx, job_count, 2);
    try pool.run();

    for (results, 0..) |r, i| try testing.expectEqual(i + 1, r);
}

test "IoPool with zero jobs" {
    var ctx: TestCtx = .{ .results = &.{} };
    var pool = IoPool(TestCtx, job1).init(testing.io, &ctx, 0);
    try pool.run();
}

test "IoPool on a single-threaded Io" {
    const job_count: usize = 16;
    var results: [job_count]usize = @splat(0);
    var ctx: TestCtx = .{ .results = &results };

    var threaded: Io.Threaded = .init_single_threaded;
    var pool = IoPool(TestCtx, job2).init(threaded.io(), &ctx, job_count);
    try pool.run();

    for (results, 0..) |r, i| try testing.expectEqual(i + 1, r);
}
