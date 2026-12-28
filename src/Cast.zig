const std = @import("std");
const Cast = @This();

writer: *std.Io.Writer,
io: std.Io,
start: std.Io.Timestamp,

pub fn init(writer: *std.Io.Writer, io: std.Io, width: u16, height: u16) !Cast {
    const timestamp = std.Io.Clock.real.now(io).toSeconds();

    try std.json.Stringify.value(.{
        .version = 2,
        .width = width,
        .height = height,
        .timestamp = timestamp,
        .title = "tape",
    }, .{}, writer);
    try writer.writeByte('\n');
    try writer.flush();

    return .{
        .writer = writer,
        .io = io,
        .start = std.Io.Clock.awake.now(io),
    };
}

fn elapsed(self: *Cast) f64 {
    const ns = self.start.durationTo(std.Io.Clock.awake.now(self.io)).toNanoseconds();
    return @as(f64, @floatFromInt(ns)) / std.time.ns_per_s;
}

pub fn output(self: *Cast, bytes: []const u8) !void {
    try self.writer.print("[{d:.6}, \"o\", ", .{self.elapsed()});
    try std.json.Stringify.encodeJsonString(bytes, .{}, self.writer);
    try self.writer.print("]\n", .{});
    try self.writer.flush();
}

pub fn resize(self: *Cast, width: u16, height: u16) !void {
    try self.writer.print("[{d:.6}, \"r\", \"{d}x{d}\"]\n", .{ self.elapsed(), width, height });
    try self.writer.flush();
}

fn incompleteTail(bytes: []const u8) usize {
    var n: usize = 1;
    while (n <= 3 and n <= bytes.len) : (n += 1) {
        const byte = bytes[bytes.len - n];

        if (byte & 0b1100_0000 == 0b1000_0000) continue;

        const needs = std.unicode.utf8ByteSequenceLength(byte) catch return 0;

        if (needs > n) return n;

        return 0;
    }
    return 0;
}

test incompleteTail {
    try std.testing.expectEqual(0, incompleteTail(""));
    try std.testing.expectEqual(0, incompleteTail("abc"));
    try std.testing.expectEqual(0, incompleteTail("é"));
    try std.testing.expectEqual(1, incompleteTail("a\xc3"));
    try std.testing.expectEqual(2, incompleteTail("\xe2\x82"));
    try std.testing.expectEqual(3, incompleteTail("\xf0\x9f\x98"));
    try std.testing.expectEqual(0, incompleteTail("\xff"));
    try std.testing.expectEqual(0, incompleteTail("\xe9\n"));
}
