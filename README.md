# zli (Zig CLI)

**Current Version:** 0.1.0

`zli` is a lightweight, type-safe command line argument parser for Zig. It uses Zig's powerful compile-time reflection (`comptime`) to generate a CLI parser directly from your configuration struct.

## Features

  * **Struct-Based Configuration:** Define your CLI args by defining a standard Zig struct.
  * [cite_start]**Type Safety:** Automatically handles `bool`, `int`, `float`, and `[]const u8` conversions[cite: 79, 80, 81].
  * [cite_start]**Subcommands:** Support for nested commands using Tagged Unions[cite: 83].
  * **Positional Arguments:** Map arguments without flags to specific fields.
  * [cite_start]**Help Generation:** Attach help strings and short flags via a `meta` configuration struct[cite: 3].

## Installation

Add `zli` to your `build.zig.zon`:

```bash
zig fetch --save git+https://github.com/your-username/zli
```

Add it to your `build.zig`:

```zig
const zli = b.dependency("zli", .{
    .target = target,
    .optimize = optimize,
});
exe.root_module.addImport("zli", zli.module("zli"));
```

## Usage

Create a struct to represent your command line arguments. Use the inner `meta` struct to define short flags (like `-v`) or help text.

```zig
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
```


### Subcommands

`zli` supports git-style subcommands using Unions.

```zig
const CommitArgs = struct {
    message: []const u8,
    pub const meta = struct {
        pub const message = zli.Prop{ .short = 'm', .help = "Commit message" };
    };
};

const Commands = union(enum) {
    commit: CommitArgs,
    status: struct {}, // Empty struct for flags-only commands
};

const AppArgs = struct {
    command: Commands,
};
```

## Roadmap & Contributing

This is currently **v0.1.0** and actively being improved.

**Upcoming Features:**

  * **Combined Short Flags:** Support for combining boolean flags (e.g., passing `-abc` instead of `-a -b -c`).
  * **Enhanced Error Reporting:** Better error messages for malformed input.
  * **Performance Optimizations:** Refinement of the parsing logic for speed.

Contributions are welcome\! If you have suggestions or want to add support for missing features, feel free to open a PR or an issue.

-----
