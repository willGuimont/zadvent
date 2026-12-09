const std = @import("std");
const Allocator = std.mem.Allocator;

pub const DSU = struct {
    const This = @This();
    parent: []usize,
    size: []usize,
    num_sets: usize,
    allocator: Allocator,

    /// Allocate and initialize disjoint-set storage for `num_elements` nodes.
    pub fn init(allocator: Allocator, num_elements: usize) !This {
        const parent = try allocator.alloc(usize, num_elements);
        errdefer allocator.free(parent);
        const size_arr = try allocator.alloc(usize, num_elements);
        for (0..num_elements) |i| {
            parent[i] = i; // Every element is its own parent initially
            size_arr[i] = 1; // Every component starts with size 1
        }
        return DSU{
            .parent = parent,
            .size = size_arr,
            .num_sets = num_elements,
            .allocator = allocator,
        };
    }

    /// Release allocated DSU buffers.
    pub fn deinit(self: This) void {
        self.allocator.free(self.parent);
        self.allocator.free(self.size);
    }

    /// Find the representative for `i`, performing path compression.
    pub fn find(self: *This, i: usize) usize {
        if (self.parent[i] != i) {
            self.parent[i] = self.find(self.parent[i]);
        }
        return self.parent[i];
    }

    /// Return true if `i` and `j` belong to the same set.
    pub fn sameSet(self: *This, i: usize, j: usize) bool {
        return self.find(i) == self.find(j);
    }

    /// Return the number of elements in the set containing `i`.
    pub fn componentSize(self: *This, i: usize) usize {
        return self.size[self.find(i)];
    }

    /// Return the number of distinct disjoint sets.
    pub fn count(self: This) usize {
        return self.num_sets;
    }

    /// Union the sets containing `i` and `j` (union by size); return true if merged.
    pub fn conj(self: *This, i: usize, j: usize) bool {
        const root_i = self.find(i);
        const root_j = self.find(j);

        if (root_i == root_j) return false;

        if (self.size[root_i] < self.size[root_j]) {
            self.parent[root_i] = root_j;
            self.size[root_j] += self.size[root_i];
        } else {
            self.parent[root_j] = root_i;
            self.size[root_i] += self.size[root_j];
        }
        self.num_sets -= 1;
        return true;
    }
};

// Unit tests
test "DSU union, find, and componentSize" {
    const allocator = std.testing.allocator;

    var dsu = try DSU.init(allocator, 5);
    defer dsu.deinit();

    try std.testing.expectEqual(dsu.find(0), 0);
    try std.testing.expectEqual(dsu.find(1), 1);
    try std.testing.expectEqual(dsu.componentSize(0), 1);
    try std.testing.expectEqual(dsu.numSets(), 5);
    try std.testing.expect(!dsu.sameSet(0, 1));

    try std.testing.expect(dsu.conj(0, 1));
    try std.testing.expect(dsu.sameSet(0, 1));
    try std.testing.expectEqual(dsu.componentSize(0), 2);
    try std.testing.expectEqual(dsu.componentSize(1), 2);
    try std.testing.expectEqual(dsu.numSets(), 4);

    try std.testing.expect(dsu.conj(1, 2));
    try std.testing.expect(dsu.sameSet(0, 2));
    try std.testing.expectEqual(dsu.componentSize(2), 3);
    try std.testing.expectEqual(dsu.numSets(), 3);

    try std.testing.expect(!dsu.conj(0, 1));
    try std.testing.expectEqual(dsu.componentSize(0), 3);
    try std.testing.expectEqual(dsu.numSets(), 3);
}
