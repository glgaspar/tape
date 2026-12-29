const std = @import("std");

const base64 = std.base64.standard.Encoder;
const cwd = std.Io.Dir.cwd;

pub fn html(init: std.process.Init, dir: []const u8, name: []const u8, path: []const u8) !void {
    var folder = try cwd().openDir(init.io, dir, .{ .iterate = true });
    defer folder.close(init.io);
    const cast = try folder.readFileAlloc(init.io, "session.cast", init.gpa, .unlimited);
    defer init.gpa.free(cast);

    var file = try cwd().createFile(init.io, path, .{ .exclusive = true, .permissions = .fromMode(0o600) });
    defer file.close(init.io);
    errdefer cwd().deleteFile(init.io, path) catch {};
    var buf: [4096]u8 = undefined;
    var fw = file.writer(init.io, &buf);
    const out = &fw.interface;

    try out.writeAll("<!doctype html><meta charset=\"utf-8\"><style>" ++
        @embedFile("report/player.css") ++ @embedFile("report/report.css") ++
        "</style><h1></h1><div id=\"player\"></div>\n<script type=\"text/plain\" id=\"name\">");
    try base64.encodeWriter(out, name);
    try out.writeAll("</script>\n<script type=\"text/plain\" id=\"cast\">");
    try base64.encodeWriter(out, cast);
    try out.writeAll("</script>\n");

    var files = folder.iterate();
    while (try files.next(init.io)) |entry| {
        const kind = std.fs.path.extension(entry.name);
        if (!std.mem.eql(u8, kind, ".png") and !std.mem.eql(u8, kind, ".txt")) continue;
        const time = std.fmt.parseInt(u64, std.fs.path.stem(entry.name), 10) catch continue;

        const bytes = try folder.readFileAlloc(init.io, entry.name, init.gpa, .unlimited);
        defer init.gpa.free(bytes);
        try out.print("<script type=\"text/plain\" data-time=\"{d}\" data-kind=\"{s}\">", .{ time, kind[1..] });
        try base64.encodeWriter(out, bytes);
        try out.writeAll("</script>\n");
    }

    try out.writeAll("<script>" ++ @embedFile("report/player.js") ++ "</script>\n<script>" ++
        @embedFile("report/report.js") ++ "</script>\n");
    try out.flush();
}

pub fn pdf(init: std.process.Init, dir: []const u8, name: []const u8, path: []const u8) !void {
    const allocator = init.arena.allocator();

    var file = try cwd().createFile(init.io, path, .{ .exclusive = true, .permissions = .fromMode(0o600) });
    defer file.close(init.io);
    errdefer cwd().deleteFile(init.io, path) catch {};

    const page = try allocator.print("{s}/export.html", .{dir});
    try html(init, dir, name, page);
    defer cwd().deleteFile(init.io, page) catch {};

    const profile = try allocator.print("{s}/export-browser", .{dir});
    defer cwd().deleteTree(init.io, profile) catch {};

    const browsers = [_][]const u8{ "google-chrome", "chromium", "chromium-browser", "brave-browser" };
    for (browsers) |browser| {
        const result = std.process.run(init.gpa, init.io, .{ .argv = &.{
            browser,
            "--headless",
            "--no-pdf-header-footer",
            "--virtual-time-budget=10000",
            try allocator.print("--user-data-dir={s}", .{profile}),
            try allocator.print("--print-to-pdf={s}", .{path}),
            page,
        } }) catch |err| switch (err) {
            error.FileNotFound => continue,
            else => return err,
        };
        defer init.gpa.free(result.stdout);
        defer init.gpa.free(result.stderr);

        if ((try file.stat(init.io)).size == 0) return error.BrowserFailed;
        return;
    }
    return error.NoBrowser;
}
