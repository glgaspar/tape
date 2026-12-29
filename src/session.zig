const std = @import("std");

/// The path for a new picture or note, named after the current second of the recording.
pub fn itemPath(init: std.process.Init, dir: []const u8, extension: []const u8) ![]const u8 {
    const start = try startTime(init, dir);
    const now = std.Io.Clock.real.now(init.io).toSeconds();
    const second: u64 = @intCast(@max(now - start, 0));
    return init.arena.allocator().print("{s}/{d:0>5}.{s}", .{ dir, second, extension });
}

fn startTime(init: std.process.Init, dir: []const u8) !i64 {
    const path = try init.arena.allocator().print("{s}/session.cast", .{dir});
    var file = try std.Io.Dir.cwd().openFile(init.io, path, .{});
    defer file.close(init.io);

    var buf: [4096]u8 = undefined;
    var fr = file.reader(init.io, &buf);
    const line = try fr.interface.takeDelimiter('\n') orelse return error.EmptyFile;

    const Header = struct { timestamp: i64 };
    const header = try std.json.parseFromSlice(Header, init.gpa, line, .{ .ignore_unknown_fields = true });
    defer header.deinit();
    return header.value.timestamp;
}
