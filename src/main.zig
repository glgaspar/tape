const std = @import("std");
const c = @import("c");
const Cast = @import("Cast.zig");
const shot = @import("shot.zig");
const session = @import("session.zig");
const report = @import("export.zig");

const posix = std.posix;
const linux = std.os.linux;

const Command = enum { rec, play, shot, note, @"export" };

pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();
    const args = try init.minimal.args.toSlice(allocator);

    if (args.len < 2) usage();
    const command = std.meta.stringToEnum(Command, args[1]) orelse usage();

    switch (command) {
        .rec, .play => {
            if (args.len != 3) usage();
            const dir = try recordingDir(init, args[2]);
            if (command == .play) return play(init, dir);
            try record(init, dir);
            std.debug.print("saved in {s}\n", .{dir});
        },
        .shot => {
            if (args.len > 3) usage();
            const wait: ?u8 = if (args.len == 3) std.fmt.parseInt(u8, args[2], 10) catch usage() else null;
            const dir = init.environ_map.get("TAPE_SESSION") orelse return error.NotRecording;
            try shot.save(init, dir, wait);
        },
        .note => {
            if (args.len < 3) usage();
            const dir = init.environ_map.get("TAPE_SESSION") orelse return error.NotRecording;
            try note(init, dir, args[2..]);
        },
        .@"export" => {
            if (args.len != 4) usage();
            const format = std.meta.stringToEnum(enum { html, pdf }, args[3]) orelse usage();
            const dir = try recordingDir(init, args[2]);
            const path = try allocator.print("{s}.{t}", .{ args[2], format });
            switch (format) {
                .html => try report.html(init, dir, args[2], path),
                .pdf => try report.pdf(init, dir, args[2], path),
            }
            std.debug.print("saved {s}\n", .{path});
        },
    }
}

fn recordingDir(init: std.process.Init, name: []const u8) ![]const u8 {
    if (!validName(name)) usage();
    const home = init.environ_map.get("HOME") orelse return error.NoHome;
    return init.arena.allocator().print("{s}/.tape/{s}", .{ home, name });
}

fn note(init: std.process.Init, dir: []const u8, words: []const []const u8) !void {
    const allocator = init.arena.allocator();
    try std.Io.Dir.cwd().writeFile(init.io, .{
        .sub_path = try session.itemPath(init, dir, "txt"),
        .data = try std.mem.join(allocator, " ", words),
        .flags = .{ .exclusive = true, .permissions = .fromMode(0o600) },
    });
}

fn validName(name: []const u8) bool {
    return name.len > 0 and name[0] != '.' and std.mem.indexOfScalar(u8, name, '/') == null;
}

test validName {
    try std.testing.expect(validName("fix-server"));
    try std.testing.expect(!validName(""));
    try std.testing.expect(!validName(".."));
    try std.testing.expect(!validName("../other"));
}

fn record(init: std.process.Init, dir: []const u8) !void {
    var ws = try windowSize();

    const cwd = std.Io.Dir.cwd();
    const allocator = init.arena.allocator();
    _ = try cwd.createDirPathStatus(init.io, std.fs.path.dirname(dir).?, .fromMode(0o700));
    try cwd.createDir(init.io, dir, .fromMode(0o700));

    const path = try allocator.print("{s}/session.cast", .{dir});
    var file = try cwd.createFile(init.io, path, .{ .exclusive = true, .permissions = .fromMode(0o600) });
    defer file.close(init.io);

    var file_buf: [4096]u8 = undefined;
    var fw = file.writer(init.io, &file_buf);
    var cast = try Cast.init(&fw.interface, init.io, ws.col, ws.row);

    const shell = init.environ_map.get("SHELL") orelse "/bin/sh";
    const shell_z = try allocator.dupeSentinel(u8, shell, 0);

    if (c.setenv("TAPE_SESSION", try allocator.dupeSentinel(u8, dir, 0), 1) != 0) return error.SetEnvFailed;

    var master: c_int = undefined;

    const saved = try posix.tcgetattr(0);
    var raw = saved;

    c.cfmakeraw(@ptrCast(&raw));
    try posix.tcsetattr(0, .FLUSH, raw);

    defer posix.tcsetattr(0, .FLUSH, saved) catch {};

    const pid = c.forkpty(&master, null, null, @ptrCast(&ws));

    switch (pid) {
        -1 => return error.ForkFailed,
        0 => {
            const argv = [_:null]?[*:0]const u8{shell_z};
            _ = std.c.execve(shell_z, &argv, std.c.environ);
            std.c._exit(127);
        },
        else => {
            var buf: [4096]u8 = undefined;
            var mask = posix.sigemptyset();
            posix.sigaddset(&mask, .WINCH);
            posix.sigprocmask(linux.SIG.BLOCK, &mask, null);
            const resize_fd = try posix.signalfd(-1, &mask, 0);

            var fds = [_]posix.pollfd{
                .{ .fd = 0, .events = posix.POLL.IN, .revents = 0 },
                .{ .fd = master, .events = posix.POLL.IN, .revents = 0 },
                .{ .fd = resize_fd, .events = posix.POLL.IN, .revents = 0 },
            };

            while (true) {
                _ = try posix.poll(&fds, -1);

                if (fds[0].revents != 0) {
                    const n = try std.posix.read(0, &buf);
                    if (n == 0) return error.InputClosed;
                    try writeAll(master, buf[0..n]);
                }

                if (fds[1].revents != 0) {
                    const n = std.posix.read(master, &buf) catch |err| switch (err) {
                        error.InputOutput => break,
                        else => return err,
                    };
                    if (n == 0) break;
                    try writeAll(1, buf[0..n]);
                    try cast.output(buf[0..n], init.gpa);
                }

                if (fds[2].revents != 0) {
                    var info: linux.signalfd_siginfo = undefined;
                    _ = try posix.read(resize_fd, std.mem.asBytes(&info));
                    ws = try windowSize();
                    _ = linux.ioctl(master, linux.T.IOCSWINSZ, @intFromPtr(&ws));
                    try cast.resize(ws.col, ws.row);
                }
            }

            _ = std.c.waitpid(pid, null, 0);
        },
    }
}

fn writeAll(fd: std.posix.fd_t, bytes: []const u8) !void {
    var rest = bytes;
    while (rest.len > 0) {
        const rc = std.os.linux.write(fd, rest.ptr, rest.len);
        switch (std.os.linux.errno(rc)) {
            .SUCCESS => rest = rest[rc..],
            .INTR => {},
            else => return error.WriteError,
        }
    }
}

fn windowSize() !posix.winsize {
    var ws: posix.winsize = undefined;
    const rc = linux.ioctl(0, linux.T.IOCGWINSZ, @intFromPtr(&ws));
    switch (linux.errno(rc)) {
        .SUCCESS => {},
        else => return error.WindowSizeError,
    }
    return ws;
}

fn usage() noreturn {
    std.debug.print(
        \\usage: tape rec|play <name>
        \\       tape export <name> html|pdf
        \\inside a recording:
        \\       tape shot [seconds]
        \\       tape note <text>
        \\
    , .{});
    std.process.exit(2);
}

fn play(init: std.process.Init, dir: []const u8) !void {
    const path = try init.arena.allocator().print("{s}/session.cast", .{dir});
    var file = try std.Io.Dir.cwd().openFile(init.io, path, .{});
    defer file.close(init.io);
    const read_buf = try init.gpa.alloc(u8, 1024 * 1024);
    defer init.gpa.free(read_buf);

    var fr = file.reader(init.io, read_buf);
    _ = try fr.interface.takeDelimiter('\n') orelse return error.EmptyFile;

    const Event = struct { f64, []const u8, []const u8 };
    var last: f64 = 0;
    while (try fr.interface.takeDelimiter('\n')) |line| {
        const event = try std.json.parseFromSlice(Event, init.gpa, line, .{});
        defer event.deinit();
        const time, const code, const data = event.value;

        if (!std.mem.eql(u8, code, "o")) continue;

        const pause = @min(time - last, 2);
        last = time;

        try init.io.sleep(.fromMilliseconds(@intFromFloat(pause * 1000)), .awake);
        try writeAll(1, data);
    }
}

test "text comparison" {
    try std.testing.expect(std.mem.eql(u8, "rec", "rec"));
    try std.testing.expect(!std.mem.eql(u8, "rec", "play"));
}

test {
    _ = Cast;
}
