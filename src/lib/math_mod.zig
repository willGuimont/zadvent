pub const gauss = @import("math/gauss.zig");
pub const geometry = @import("math/geometry.zig");

test {
    @import("std").testing.refAllDecls(@This());
}
