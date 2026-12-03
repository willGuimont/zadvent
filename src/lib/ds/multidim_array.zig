const std = @import("std");

/// A generic N-dimensional array stored as a contiguous block of memory.
/// Uses row-major ordering for index calculation.
///
/// The rank `N` is known at comptime, so dimensions and indices are plain
/// `[N]usize` arrays: anonymous literals like `.{ y, x }` coerce directly, and
/// passing the wrong number of indices is a compile error.
///
/// Example usage:
///   var arr = try MultiDimArray(i32, 3).init(allocator, .{ 3, 4, 5 });
///   defer arr.deinit();
///   arr.set(.{ 1, 2, 3 }, 42);
///   const value = arr.get(.{ 1, 2, 3 });
pub fn MultiDimArray(comptime T: type, comptime N: usize) type {
    if (N == 0) @compileError("MultiDimArray requires at least one dimension");

    return struct {
        const Self = @This();
        pub const Index = [N]usize;

        data: []T,
        dims: Index,
        strides: Index,
        allocator: std.mem.Allocator,

        /// Initialize a new array with the given dimensions.
        /// All elements are undefined.
        pub fn init(allocator: std.mem.Allocator, dims: Index) !Self {
            var strides: Index = undefined;
            var total: usize = 1;
            var i: usize = N;
            while (i > 0) {
                i -= 1;
                if (dims[i] == 0) return error.InvalidDimensions;
                strides[i] = total;
                total *= dims[i];
            }

            return .{
                .data = try allocator.alloc(T, total),
                .dims = dims,
                .strides = strides,
                .allocator = allocator,
            };
        }

        /// Initialize with `value` everywhere.
        pub fn initDefault(allocator: std.mem.Allocator, dims: Index, value: T) !Self {
            var arr = try Self.init(allocator, dims);
            arr.fill(value);
            return arr;
        }

        /// Free the backing memory. The array must not be used afterwards.
        pub fn deinit(self: *Self) void {
            self.allocator.free(self.data);
            self.* = undefined;
        }

        /// Return an independent copy, allocated with the same allocator.
        pub fn clone(self: Self) !Self {
            var copy = self;
            copy.data = try self.allocator.dupe(T, self.data);
            return copy;
        }

        /// Flat index into `data` for the given indices.
        pub fn flatIndex(self: Self, idx: Index) usize {
            var flat: usize = 0;
            inline for (0..N) |i| {
                std.debug.assert(idx[i] < self.dims[i]);
                flat += idx[i] * self.strides[i];
            }
            return flat;
        }

        /// Whether `idx` is within bounds (signed, so neighbours like `x - 1` can be checked).
        pub fn inBounds(self: Self, idx: [N]isize) bool {
            inline for (0..N) |i| {
                if (idx[i] < 0 or idx[i] >= self.dims[i]) return false;
            }
            return true;
        }

        pub fn get(self: Self, idx: Index) T {
            return self.data[self.flatIndex(idx)];
        }

        pub fn set(self: *Self, idx: Index, value: T) void {
            self.data[self.flatIndex(idx)] = value;
        }

        pub fn getPtr(self: *Self, idx: Index) *T {
            return &self.data[self.flatIndex(idx)];
        }

        /// Fill the entire array with a single value.
        pub fn fill(self: *Self, value: T) void {
            @memset(self.data, value);
        }

        /// Total number of elements.
        pub fn len(self: Self) usize {
            return self.data.len;
        }
    };
}

const testing = std.testing;

test "MultiDimArray 2D basic operations" {
    var arr = try MultiDimArray(i32, 2).init(testing.allocator, .{ 3, 4 });
    defer arr.deinit();

    arr.set(.{ 0, 0 }, 10);
    arr.set(.{ 1, 2 }, 42);
    arr.set(.{ 2, 3 }, 99);

    try testing.expectEqual(10, arr.get(.{ 0, 0 }));
    try testing.expectEqual(42, arr.get(.{ 1, 2 }));
    try testing.expectEqual(99, arr.get(.{ 2, 3 }));
    try testing.expectEqual(12, arr.len());
}

test "MultiDimArray 3D row-major layout" {
    var arr = try MultiDimArray(i32, 3).init(testing.allocator, .{ 2, 3, 4 });
    defer arr.deinit();

    arr.set(.{ 0, 0, 0 }, 1);
    arr.set(.{ 1, 2, 3 }, 123);

    try testing.expectEqual(1, arr.get(.{ 0, 0, 0 }));
    try testing.expectEqual(123, arr.get(.{ 1, 2, 3 }));
    try testing.expectEqual(23, arr.flatIndex(.{ 1, 2, 3 }));
    try testing.expectEqual(123, arr.data[23]);
}

test "MultiDimArray runtime indices" {
    var arr = try MultiDimArray(usize, 2).init(testing.allocator, .{ 2, 3 });
    defer arr.deinit();

    for (0..2) |i| for (0..3) |j| arr.set(.{ i, j }, i * 10 + j);
    for (0..2) |i| for (0..3) |j| try testing.expectEqual(i * 10 + j, arr.get(.{ i, j }));
}

test "MultiDimArray fill and initDefault" {
    var arr = try MultiDimArray(usize, 2).initDefault(testing.allocator, .{ 2, 3 }, 99);
    defer arr.deinit();
    for (arr.data) |v| try testing.expectEqual(99, v);

    arr.fill(7);
    for (arr.data) |v| try testing.expectEqual(7, v);
}

test "MultiDimArray pointer modification" {
    var arr = try MultiDimArray(i32, 2).init(testing.allocator, .{ 2, 2 });
    defer arr.deinit();

    arr.getPtr(.{ 1, 1 }).* = 55;
    try testing.expectEqual(55, arr.get(.{ 1, 1 }));
}

test "MultiDimArray clone is independent" {
    var arr = try MultiDimArray(i32, 2).initDefault(testing.allocator, .{ 2, 2 }, 1);
    defer arr.deinit();

    var copy = try arr.clone();
    defer copy.deinit();

    copy.set(.{ 0, 1 }, 5);
    try testing.expectEqual(1, arr.get(.{ 0, 1 }));
    try testing.expectEqual(5, copy.get(.{ 0, 1 }));
}

test "MultiDimArray inBounds" {
    var arr = try MultiDimArray(u8, 2).init(testing.allocator, .{ 2, 3 });
    defer arr.deinit();

    try testing.expect(arr.inBounds(.{ 0, 0 }));
    try testing.expect(arr.inBounds(.{ 1, 2 }));
    try testing.expect(!arr.inBounds(.{ -1, 0 }));
    try testing.expect(!arr.inBounds(.{ 2, 0 }));
    try testing.expect(!arr.inBounds(.{ 0, 3 }));
}

test "MultiDimArray rejects zero dimension" {
    try testing.expectError(error.InvalidDimensions, MultiDimArray(u8, 2).init(testing.allocator, .{ 0, 3 }));
}
