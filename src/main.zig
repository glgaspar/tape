const std = @import("std");
const c = @import("c");

const Command = enum { rec, play };

pub fn main(init: std.process.Init) !void {
    _ = &c.forkpty;

    const allocator = init.arena.allocator();
    const args = try init.minimal.args.toSlice(allocator);

    if (args.len != 3) usage();

    const command = std.meta.stringToEnum(Command, args[1]) orelse usage();

    switch (command) {
        .rec => {
            std.debug.print("recording to {s}\n", .{args[2]});
        },
        .play => {
            std.debug.print("playing {s}\n", .{args[2]});
        },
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
