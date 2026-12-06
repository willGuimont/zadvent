// Core graph types
pub const core = @import("graph/core.zig");
pub const Edge = core.Edge;

// Graph algorithms
pub const adjacency = @import("graph/adjacency.zig");
pub const floyd_warshall = @import("graph/floyd_warshall.zig");
pub const kruskal = @import("graph/kruskal.zig");
pub const prim = @import("graph/prim.zig");

test {
    @import("std").testing.refAllDecls(@This());
}
