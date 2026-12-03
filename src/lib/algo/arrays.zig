const std = @import("std");

/// Partitions `items` in-place so the `k` largest elements occupy `items[0..k]` in arbitrary order.
/// quickselect with desc sorting will return top k
pub fn quickselect(
    comptime T: type,
    items: []T,
    k: usize,
    context: anytype,
    comptime lessThanFn: fn (@TypeOf(context), lhs: T, rhs: T) bool,
) []T {
    if (k == 0 or items.len == 0) return items[0..0];
    if (k >= items.len) return items;

    var prng = std.Random.DefaultPrng.init(0xdeadbeef);
    const rand = prng.random();

    var left: usize = 0;
    var right: usize = items.len - 1;

    while (left < right) {
        const pivot_idx = rand.intRangeAtMost(usize, left, right);
        const pivot = items[pivot_idx];
        // Move pivot at the end
        std.mem.swap(T, &items[pivot_idx], &items[right]);
        // Go from left to right, moving elements smaller than pivot at the begining
        var store_idx = left;
        for (left..right) |i| {
            if (lessThanFn(context, items[i], pivot)) {
                std.mem.swap(T, &items[store_idx], &items[i]);
                store_idx += 1;
            }
        }
        // Move pivot in place
        std.mem.swap(T, &items[store_idx], &items[right]);

        // Check if we reached top k
        if (store_idx == k) break;
        if (store_idx < k) {
            // Keep store_idx first elements, then continue to find the remainder
            left = store_idx + 1;
        } else {
            if (store_idx == 0) break;
            // Continue partition
            right = store_idx - 1;
        }
    }

    return items[0..k];
}

test "quickselect" {
    var array = [_]u32{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 };
    const k: usize = 3;
    const top_k = quickselect(u32, &array, k, {}, std.sort.desc(u32));
    var mult: u32 = 1;
    for (0..k) |i| {
        mult *= top_k[i];
    }
    try std.testing.expectEqual(9 * 8 * 7, mult);
}
