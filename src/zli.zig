const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const print = std.debug.print;

pub const Prop = struct {
    short: ?u8 = null,
    help: []const u8 = "No help provided",
    positional: bool = false,
};

pub fn CliParser(comptime T: type) type {
    const info = @typeInfo(T);

    if (info != .@"struct") {
        @compileError("CliParser expects a struct type");
    }

    const fields = info.@"struct".fields;

    return struct {
        const Self = @This();

        const flag_count: usize = blk: {
            var count: usize = 0;
            for (fields) |f| {
                const ti = @typeInfo(f.type);
                const is_union = ti == .@"union";
                const is_optional_union = ti == .optional and @typeInfo(ti.optional.child) == .@"union";
                if (!is_union and !is_optional_union) {
                    count += 1;
                }
            }
            break :blk count;
        };

        const flag_names: [flag_count][]const u8 = blk: {
            var names: [flag_count][]const u8 = undefined;
            var i: usize = 0;
            for (fields) |f| {
                const ti = @typeInfo(f.type);
                const is_union = ti == .@"union";
                const is_optional_union = ti == .optional and @typeInfo(ti.optional.child) == .@"union";
                if (!is_union and !is_optional_union) {
                    names[i] = f.name;
                    i += 1;
                }
            }
            break :blk names;
        };

        const command_count: usize = blk: {
            var count: usize = 0;
            for (fields) |f| {
                const ti = @typeInfo(f.type);
                if (ti == .@"union") {
                    count += 1;
                } else if (ti == .optional) {
                    const child = @typeInfo(ti.optional.child);
                    if (child == .@"union") {
                        count += 1;
                    }
                }
            }
            break :blk count;
        };

        const command_field_names: [command_count][]const u8 = blk: {
            var names: [command_count][]const u8 = undefined;
            var i: usize = 0;
            for (fields) |f| {
                const ti = @typeInfo(f.type);
                const is_union = ti == .@"union";
                const is_optional_union = ti == .optional and @typeInfo(ti.optional.child) == .@"union";

                if (is_union or is_optional_union) {
                    names[i] = f.name;
                    i += 1;
                }
            }
            break :blk names;
        };

        fn getUnionInfo(comptime FieldType: type) std.builtin.Type.Union {
            const ti = @typeInfo(FieldType);
            if (ti == .@"union") {
                return ti.@"union";
            } else if (ti == .optional) {
                return @typeInfo(ti.optional.child).@"union";
            }
            unreachable;
        }

        const props: [fields.len]Prop = blk: {
            var p: [fields.len]Prop = undefined;
            for (fields, 0..) |f, i| {
                p[i] = getMeta(f.name);
            }
            break :blk p;
        };

        const pos_index: ?usize = blk: {
            for (props, 0..) |p, i| {
                if (p.positional) {
                    break :blk i;
                }
            }
            break :blk null;
        };

        fn getMeta(comptime field_name: []const u8) Prop {
            if (!@hasDecl(T, "meta")) return Prop{};

            const MetaStruct = @TypeOf(T.meta);
            if (@hasField(MetaStruct, field_name)) {
                const user_prop = @field(T.meta, field_name);
                const UserPropType = @TypeOf(user_prop);
                return Prop{
                    .short = if (@hasField(UserPropType, "short")) user_prop.short else null,
                    .help = if (@hasField(UserPropType, "help")) user_prop.help else "No help provided",
                    .positional = if (@hasField(UserPropType, "positional")) user_prop.positional else false,
                };
            }
            return Prop{};
        }

        field: T,
        arena: std.heap.ArenaAllocator,
        allocator: Allocator,
        args: std.process.ArgIterator,
        set: [fields.len]bool,

        pub fn init(allocator: Allocator) !Self {
            var self: Self = undefined;
            self.arena = std.heap.ArenaAllocator.init(allocator);
            self.allocator = self.arena.allocator();
            self.args = try std.process.argsWithAllocator(allocator);

            self.initFields();
            return self;
        }

        fn initWithoutArgs(allocator: Allocator) !Self {
            var self: Self = undefined;
            self.arena = std.heap.ArenaAllocator.init(allocator);
            self.allocator = self.arena.allocator();
            self.args = undefined; // Won't be used

            self.initFields();
            return self;
        }

        fn initFields(self: *Self) void {
            inline for (fields, 0..) |f, i| {
                if (f.defaultValue()) |val| {
                    @field(self.field, f.name) = val;
                    self.set[i] = true;
                } else {
                    self.set[i] = false;
                }
            }
        }

        pub fn deinit(self: *Self) void {
            self.arena.deinit();
        }

        fn findFlagIndex(name: []const u8) ?usize {
            inline for (fields, 0..) |f, i| {
                const ti = @typeInfo(f.type);
                const is_union = ti == .@"union";
                const is_optional_union = ti == .optional and @typeInfo(ti.optional.child) == .@"union";
                if (!is_union and !is_optional_union) {
                    if (std.mem.eql(u8, name, f.name)) {
                        return i;
                    }
                }
            }
            return null;
        }

        fn findShortIndex(short: u8) ?usize {
            inline for (props, 0..) |p, i| {
                if (p.short) |s| {
                    if (s == short) return i;
                }
            }
            return null;
        }

        fn isCommand(name: []const u8) bool {
            inline for (fields) |f| {
                const ti = @typeInfo(f.type);
                const is_union = ti == .@"union";
                const is_optional_union = ti == .optional and @typeInfo(ti.optional.child) == .@"union";

                if (is_union or is_optional_union) {
                    const union_info = getUnionInfo(f.type);
                    inline for (union_info.fields) |variant| {
                        if (std.mem.eql(u8, name, variant.name)) {
                            return true;
                        }
                    }
                }
            }
            return false;
        }

        fn isFlag(str: []const u8) ?usize {
            if (str.len < 2) return null;
            if (str[0] != '-') return null;
            if (str.len == 2 and str[1] != '-') return findShortIndex(str[1]);
            if (str.len > 2 and str[1] == '-') return findFlagIndex(str[2..]);
            return null;
        }

        fn fieldIsBool(idx: usize) bool {
            inline for (fields, 0..) |f, i| {
                if (i == idx) {
                    return f.type == bool;
                }
            }
            return false;
        }

        fn setBoolField(self: *Self, idx: usize) void {
            inline for (fields, 0..) |f, i| {
                if (f.type == bool) {
                    // Runtime check
                    if (i == idx) {
                        @field(self.field, f.name) = true;
                        return;
                    }
                }
            }
        }

        fn setField(self: *Self, idx: usize, value_str: []const u8) !void {
            inline for (fields, 0..) |f, i| {
                const ti = @typeInfo(f.type);
                const is_union = ti == .@"union";
                const is_optional_union = ti == .optional and @typeInfo(ti.optional.child) == .@"union";

                if (!is_union and !is_optional_union) {
                    if (i == idx) {
                        @field(self.field, f.name) = try parseValue(f.type, value_str);
                        return;
                    }
                }
            }
        }

        fn parseValue(comptime FieldType: type, str: []const u8) !FieldType {
            if (FieldType == bool) {
                return true;
            } else if (FieldType == []const u8) {
                return str;
            } else if (@typeInfo(FieldType) == .int) {
                return try std.fmt.parseInt(FieldType, str, 10);
            } else if (@typeInfo(FieldType) == .float) {
                return try std.fmt.parseFloat(FieldType, str);
            } else {
                @compileError("Unsupported field type for CLI parsing");
            }
        }

        fn handleCommand(self: *Self, iter: *std.process.ArgIterator, variant_name: []const u8) !void {
            inline for (fields, 0..) |f, field_idx| {
                const ti = @typeInfo(f.type);

                if (ti == .@"union") {
                    inline for (ti.@"union".fields) |variant| {
                        if (std.mem.eql(u8, variant_name, variant.name)) {
                            var sub = try CliParser(variant.type).initWithoutArgs(self.allocator);
                            const result = try sub.parseWithIter(iter);
                            @field(self.field, f.name) = @unionInit(f.type, variant.name, result);
                            self.set[field_idx] = true;
                            return;
                        }
                    }
                } else if (ti == .optional) {
                    const child_ti = @typeInfo(ti.optional.child);
                    if (child_ti == .@"union") {
                        inline for (child_ti.@"union".fields) |variant| {
                            if (std.mem.eql(u8, variant_name, variant.name)) {
                                var sub = try CliParser(variant.type).initWithoutArgs(self.allocator);
                                const result = try sub.parseWithIter(iter);
                                @field(self.field, f.name) = @unionInit(ti.optional.child, variant.name, result);
                                self.set[field_idx] = true;
                                return;
                            }
                        }
                    }
                }
            }
        }

        fn parseWithIter(self: *Self, iter: *std.process.ArgIterator) !T {
            while (iter.next()) |arg| {
                // Check if it's a flag
                if (isFlag(arg)) |idx| {
                    if (fieldIsBool(idx)) {
                        self.setBoolField(idx);
                        self.set[idx] = true;
                    } else {
                        const value = iter.next() orelse {
                            print("Error: flag '{s}' requires a value\n", .{arg});
                            return error.MissingFlagValue;
                        };
                        try self.setField(idx, value);
                        self.set[idx] = true;
                    }
                } else if (isCommand(arg)) {
                    try self.handleCommand(iter, arg);
                } else {
                    if (pos_index) |idx| {
                        try self.setField(idx, arg);
                        self.set[idx] = true;
                    } else {
                        print("Error: unexpected argument '{s}'\n", .{arg});
                        return error.UnexpectedArgument;
                    }
                }
            }

            inline for (fields, 0..) |f, i| {
                if (!self.set[i]) {
                    print("Error: required field '{s}' was not provided\n", .{f.name});
                    return error.MissingRequiredField;
                }
            }

            return self.field;
        }

        pub fn parse(self: *Self) !T {
            _ = self.args.skip();
            return self.parseWithIter(&self.args);
        }
    };
}
