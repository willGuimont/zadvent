pub const arrays = @import("algo/arrays.zig");

test {
    @import("std").testing.refAllDecls(@This());
}
