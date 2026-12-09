const std = @import("std");
const Allocator = std.mem.Allocator;

/// Generic Disjoint Set Union (Union-Find) backed by an unsigned integer type `T`
/// (e.g. `u16`, `u32`, `usize`) using union by size and iterative path halving.
pub fn DSU(comptime T: type) type {
    comptime {
        const info = @typeInfo(T);
        if (info != .int or info.int.signedness != .unsigned) {
            @compileError("DSU backing type must be an unsigned integer");
        }
    }

    return struct {
        const Self = @This();
        parent: []T,
        size: []T,
        num_sets: T,
        allocator: Allocator,

        /// Allocate and initialize disjoint-set storage for `num_elements` nodes.
        pub fn init(allocator: Allocator, num_elements: usize) !Self {
            std.debug.assert(num_elements <= std.math.maxInt(T));
            const parent = try allocator.alloc(T, num_elements);
            errdefer allocator.free(parent);
            const size_arr = try allocator.alloc(T, num_elements);
            for (0..num_elements) |i| {
                parent[i] = @intCast(i); // Every element is its own parent initially
                size_arr[i] = 1; // Every component starts with size 1
            }
            return Self{
                .parent = parent,
                .size = size_arr,
                .num_sets = @intCast(num_elements),
                .allocator = allocator,
            };
        }

        /// Release allocated DSU buffers.
        pub fn deinit(self: Self) void {
            self.allocator.free(self.parent);
            self.allocator.free(self.size);
        }

        /// Find the representative for `i`, performing iterative path halving.
        pub fn find(self: *Self, i: T) T {
            var x = i;
            while (true) {
                const xi: usize = @intCast(x);
                const p = self.parent[xi];
                if (p == x) return x;
                const gp = self.parent[@intCast(p)];
                self.parent[xi] = gp;
                x = gp;
            }
        }

        /// Return true if `i` and `j` belong to the same set.
        pub fn sameSet(self: *Self, i: T, j: T) bool {
            return self.find(i) == self.find(j);
        }

        /// Return the number of elements in the set containing `i`.
        pub fn componentSize(self: *Self, i: T) T {
            return self.size[@intCast(self.find(i))];
        }

        /// Return the number of distinct disjoint sets.
        pub fn numSets(self: Self) T {
            return self.num_sets;
        }

        /// Union the sets containing `i` and `j` (union by size); return true if merged.
        pub fn conj(self: *Self, i: T, j: T) bool {
            const root_i = self.find(i);
            const root_j = self.find(j);

            if (root_i == root_j) return false;

            const ri: usize = @intCast(root_i);
            const rj: usize = @intCast(root_j);
            if (self.size[ri] < self.size[rj]) {
                self.parent[ri] = root_j;
                self.size[rj] += self.size[ri];
            } else {
                self.parent[rj] = root_i;
                self.size[ri] += self.size[rj];
            }
            self.num_sets -= 1;
            return true;
        }
    };
}

// Unit tests
test "DSU union, find, componentSize, and numSets" {
    const allocator = std.testing.allocator;

    inline for (.{ u16, u32, usize }) |T| {
        var dsu = try DSU(T).init(allocator, 5);
        defer dsu.deinit();

        try std.testing.expectEqual(@as(T, 0), dsu.find(0));
        try std.testing.expectEqual(@as(T, 1), dsu.find(1));
        try std.testing.expectEqual(@as(T, 1), dsu.componentSize(0));
        try std.testing.expectEqual(@as(T, 5), dsu.numSets());
        try std.testing.expect(!dsu.sameSet(0, 1));

        try std.testing.expect(dsu.conj(0, 1));
        try std.testing.expect(dsu.sameSet(0, 1));
        try std.testing.expectEqual(@as(T, 2), dsu.componentSize(0));
        try std.testing.expectEqual(@as(T, 2), dsu.componentSize(1));
        try std.testing.expectEqual(@as(T, 4), dsu.numSets());

        try std.testing.expect(dsu.conj(1, 2));
        try std.testing.expect(dsu.sameSet(0, 2));
        try std.testing.expectEqual(@as(T, 3), dsu.componentSize(2));
        try std.testing.expectEqual(@as(T, 3), dsu.numSets());

        try std.testing.expect(!dsu.conj(0, 1));
        try std.testing.expectEqual(@as(T, 3), dsu.componentSize(0));
        try std.testing.expectEqual(@as(T, 3), dsu.numSets());
    }
}
