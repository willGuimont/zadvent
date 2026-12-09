pub const dsu = @import("ds/dsu.zig");
pub const min_heap = @import("ds/min_heap.zig");
pub const multidim_array = @import("ds/multidim_array.zig");
pub const queue = @import("ds/queue.zig");
pub const stack = @import("ds/stack.zig");

test {
    @import("std").testing.refAllDecls(@This());
}
