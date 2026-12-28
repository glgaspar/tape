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
