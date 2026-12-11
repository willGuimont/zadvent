const std = @import("std");

/// Generic undirected weighted edge between two vertices `u` and `v`.
/// The meaning of the vertex indices is defined by the caller.
pub const Edge = struct {
    u: usize,
    v: usize,
    weight: f32,
};

/// What a graph traversal (`bfs`, `dfs`, ...) does after visiting a node.
pub const Action = enum {
    /// Expand the node's neighbors and keep going.
    @"continue",
    /// Do not expand the node's neighbors, but keep going.
    skip,
    /// End the traversal immediately.
    stop,
};
