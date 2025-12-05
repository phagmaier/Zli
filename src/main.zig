const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const print = std.debug.print;
const ZliMod = @import("zli.zig");

const Commit = struct {
    message: []const u8,
    amend: bool = false,

    pub const meta = .{
        .message = .{ .short = 'm', .help = "Commit message" },
        .amend = .{ .short = 'a', .help = "Amend previous commit" },
    };
};

const Push = struct {
    force: bool = false,
    remote: []const u8 = "origin",

    pub const meta = .{
        .force = .{ .short = 'f', .help = "Force push" },
        .remote = .{ .short = 'r', .help = "Remote name" },
    };
};

const MyArgs = struct {
    verbose: bool = false,
    output: []const u8 = "out.txt",
    count: u32 = 1,
    input: []const u8 = "",

    command: ?union(enum) {
        commit: Commit,
        push: Push,
    } = null,

    pub const meta = .{
        .verbose = .{ .short = 'v', .help = "Enable verbose output" },
        .output = .{ .short = 'o', .help = "Output file path" },
        .count = .{ .short = 'n', .help = "Number of iterations" },
        .input = .{ .positional = true, .help = "Input file" },
    };
};

const Parser = ZliMod.CliParser(MyArgs);

pub fn main() !void {
    var da = std.heap.DebugAllocator(.{}){};
    const allocator = if (builtin.mode == .Debug)
        da.allocator()
    else
        std.heap.smp_allocator;

    defer _ = da.deinit();

    var parser = try Parser.init(allocator);
    defer parser.deinit();

    const args = try parser.parse();

    print("\n=== Parsed Result ===\n", .{});
    print("verbose: {}\n", .{args.verbose});
    print("output: {s}\n", .{args.output});
    print("count: {d}\n", .{args.count});
    print("input: {s}\n", .{args.input});

    if (args.command) |cmd| {
        switch (cmd) {
            .commit => |c| {
                print("command: commit\n", .{});
                print("  message: {s}\n", .{c.message});
                print("  amend: {}\n", .{c.amend});
            },
            .push => |p| {
                print("command: push\n", .{});
                print("  force: {}\n", .{p.force});
                print("  remote: {s}\n", .{p.remote});
            },
        }
    } else {
        print("command: none\n", .{});
    }
}
