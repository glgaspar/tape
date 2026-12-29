const std = @import("std");
const Translator = @import("translate_c").Translator;

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{}); // which CPU and OS: yours, by default
    const optimize = b.standardOptimizeOption(.{}); // debug or release

    const c: Translator = .init(b.dependency("translate_c", .{}), .{
        .c_source_file = b.path("src/c.h"),
        .target = target,
        .optimize = optimize,
        .link_system_libs = &.{ .{ .name = "x11" }, .{ .name = "libpng" } },
    });

    // the program: its name and its first file
    const exe = b.addExecutable(.{
        .name = "tape",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true, // use the system's C library
            .imports = &.{.{ .name = "c", .module = c.mod }}, // allows @import("c")
        }),
    });
    b.installArtifact(exe); // "zig build" puts it in zig-out/bin

    // "zig build run -- a b" runs it with the arguments a and b
    const run = b.addRunArtifact(exe);
    run.addPassthruArgs();
    b.step("run", "Run tape").dependOn(&run.step);

    const tests = b.addTest(.{ .root_module = exe.root_module });
    b.step("test", "Run tests").dependOn(&b.addRunArtifact(tests).step);
}
