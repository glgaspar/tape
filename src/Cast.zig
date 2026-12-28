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
