const std = @import("std");
const c = @import("c");

pub fn save(init: std.process.Init, path: []const u8, wait: ?u8) !void {
    if (std.Io.Dir.cwd().access(init.io, path, .{})) |_| return error.PathAlreadyExists else |_| {}

    const display = c.XOpenDisplay(null) orelse return error.NoDisplay;
    defer _ = c.XCloseDisplay(display);
    const root = c.XDefaultRootWindow(display);

    const terminal = if (wait == null) try activeWindow(display, root) else null;
    if (terminal) |window| {
        _ = c.XIconifyWindow(display, window, c.XDefaultScreen(display));
        _ = c.XFlush(display);
    }
    defer if (terminal) |window| activate(display, root, window);

    const pause: std.Io.Duration = if (wait) |seconds| .fromSeconds(seconds) else .fromMilliseconds(500);
    try init.io.sleep(pause, .awake);

    var attr: c.XWindowAttributes = undefined;
    if (c.XGetWindowAttributes(display, root, &attr) == 0) return error.NoWindowSize;

    const image = c.XGetImage(display, root, 0, 0, @intCast(attr.width), @intCast(attr.height), c.XAllPlanes(), c.ZPixmap) orelse return error.NoImage;
    defer _ = image.*.f.destroy_image.?(image);
    if (image.*.bits_per_pixel != 32) return error.UnsupportedScreen;

    const len: usize = @intCast(image.*.bytes_per_line * image.*.height);
    const pixels = image.*.data[0..len];
    var i: usize = 3;
    while (i < pixels.len) : (i += 4) pixels[i] = 255;

    var png = std.mem.zeroes(c.png_image);
    png.version = c.PNG_IMAGE_VERSION;
    png.width = @intCast(image.*.width);
    png.height = @intCast(image.*.height);
    png.format = c.PNG_FORMAT_BGRA;
    png.flags = c.PNG_IMAGE_FLAG_FAST;

    var size: c.png_alloc_size_t = 0;
    if (c.png_image_write_to_memory(&png, null, &size, 0, pixels.ptr, image.*.bytes_per_line, null) == 0) return error.PngFailed;
    const bytes = try init.gpa.alloc(u8, size);
    defer init.gpa.free(bytes);
    if (c.png_image_write_to_memory(&png, bytes.ptr, &size, 0, pixels.ptr, image.*.bytes_per_line, null) == 0) return error.PngFailed;

    try std.Io.Dir.cwd().writeFile(init.io, .{
        .sub_path = path,
        .data = bytes[0..size],
        .flags = .{ .exclusive = true, .permissions = .fromMode(0o600) },
    });
}

fn activeWindow(display: *c.Display, root: c.Window) !c.Window {
    const name = c.XInternAtom(display, "_NET_ACTIVE_WINDOW", 0);
    var kind: c.Atom = undefined;
    var format: c_int = undefined;
    var count: c_ulong = 0;
    var left: c_ulong = undefined;
    var data: [*c]u8 = null;
    _ = c.XGetWindowProperty(display, root, name, 0, 1, 0, c.XA_WINDOW, &kind, &format, &count, &left, &data);
    if (data == null) return error.NoActiveWindow;
    defer _ = c.XFree(data);
    if (count == 0) return error.NoActiveWindow;

    const window = std.mem.bytesToValue(c.Window, data[0..@sizeOf(c.Window)]);
    if (window == 0) return error.NoActiveWindow;
    return window;
}

fn activate(display: *c.Display, root: c.Window, window: c.Window) void {
    var event = std.mem.zeroes(c.XEvent);
    event.xclient.type = c.ClientMessage;
    event.xclient.window = window;
    event.xclient.message_type = c.XInternAtom(display, "_NET_ACTIVE_WINDOW", 0);
    event.xclient.format = 32;
    event.xclient.data.l[0] = 2;
    _ = c.XSendEvent(display, root, 0, c.SubstructureRedirectMask | c.SubstructureNotifyMask, &event);
}
