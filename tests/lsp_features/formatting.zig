const std = @import("std");
const zls = @import("zls");

const Context = @import("../context.zig").Context;

const types = zls.lsp.types;
const offsets = zls.offsets;

const allocator: std.mem.Allocator = std.testing.allocator;

fn testFormatting(before: []const u8, after: []const u8, options: struct {
    formatter_path: ?[]const u8 = null,
    formatter_args: []const []const u8 = &.{},
}) !void {
    var ctx: Context = try .init();
    defer ctx.deinit();

    if (options.formatter_path) |path| {
        ctx.server.config_manager.config.formatter_path = path;
        ctx.server.config_manager.config.formatter_args = options.formatter_args;
    }

    const uri = try ctx.addDocument(.{ .source = before });

    const params: types.document_formatting.Params = .{
        .textDocument = .{ .uri = uri.raw },
        .options = .{
            .tabSize = 4,
            .insertSpaces = true,
        },
    };

    const response = try ctx.server.sendRequestSync(ctx.arena.allocator(), "textDocument/formatting", params);

    if (response) |text_edits| {
        const actual = try zls.diff.applyTextEdits(allocator, before, text_edits, ctx.server.offset_encoding);
        defer allocator.free(actual);
        try zls.testing.expectEqualStrings(after, actual);
    } else {
        try zls.testing.expectEqualStrings(before, after);
    }
}

test "formatting - builtin" {
    const unformatted =
        \\pub fn main() void {
        \\const x = 1;
        \\_ = x;
        \\}
        \\
    ;
    const formatted =
        \\pub fn main() void {
        \\    const x = 1;
        \\    _ = x;
        \\}
        \\
    ;
    try testFormatting(unformatted, formatted, .{});
}

test "formatting - already formatted returns null" {
    const formatted =
        \\pub fn main() void {
        \\    const x = 1;
        \\    _ = x;
        \\}
        \\
    ;
    try testFormatting(formatted, formatted, .{});
}

test "formatting - external formatter" {
    var ctx: Context = try .init();
    defer ctx.deinit();

    const zig_exe = ctx.server.config_manager.config.zig_exe_path orelse return;

    const unformatted =
        \\pub fn main() void {
        \\const x = 1;
        \\_ = x;
        \\}
        \\
    ;
    const formatted =
        \\pub fn main() void {
        \\    const x = 1;
        \\    _ = x;
        \\}
        \\
    ;

    try testFormatting(unformatted, formatted, .{
        .formatter_path = zig_exe,
        .formatter_args = &.{ "fmt", "--stdin" },
    });
}

test "formatting - external formatter failure" {
    std.testing.log_level = .err;
    defer std.testing.log_level = .warn;

    const unformatted =
        \\pub fn main() void {
        \\const x = 1;
        \\_ = x;
        \\}
        \\
    ;

    // A non-existent command should fail gracefully without crashing
    try testFormatting(unformatted, unformatted, .{
        .formatter_path = "non_existent_formatter_executable_12345",
        .formatter_args = &.{},
    });
}

