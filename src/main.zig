const std = @import("std");
const c = @import("c");

const posix = std.posix;
const Command = enum { rec, play };

pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();
    const args = try init.minimal.args.toSlice(allocator);

    if (args.len != 3) usage();

    const command = std.meta.stringToEnum(Command, args[1]) orelse usage();

    switch (command) {
        .rec => {
            std.debug.print("recording to {s}\n", .{args[2]});
            try record(init);
        },
        .play => {
            std.debug.print("playing {s}\n", .{args[2]});
        },
    }
}

fn record(init: std.process.Init) !void {
    const shell = init.environ_map.get("SHELL") orelse "/bin/sh";
    const shell_z = try init.arena.allocator().dupeSentinel(u8, shell, 0);

    var master: c_int = undefined;

    const saved = try posix.tcgetattr(0);
    var raw = saved;

    c.cfmakeraw(@ptrCast(&raw));
    try posix.tcsetattr(0, .FLUSH, raw);

    defer posix.tcsetattr(0, .FLUSH, saved) catch {};

    const pid = c.forkpty(&master, null, null, null);

    switch (pid) {
        -1 => return error.ForkFailed,
        0 => {
            const argv = [_:null]?[*:0]const u8{shell_z};
            _ = std.c.execve(shell_z, &argv, std.c.environ);
            std.c._exit(127);
        },
        else => {
            var buf: [4096]u8 = undefined;

            var fds = [_]posix.pollfd{
                .{ .fd = 0, .events = posix.POLL.IN, .revents = 0 },
                .{ .fd = master, .events = posix.POLL.IN, .revents = 0 },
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

fn usage() noreturn {
    std.debug.print("usage: xlog rec|play <file.cast>\n", .{});
    std.process.exit(2);
}

test "text comparison" {
    try std.testing.expect(std.mem.eql(u8, "rec", "rec"));
    try std.testing.expect(!std.mem.eql(u8, "rec", "play"));
}
