const std = @import("std");
const builtin = @import("builtin");

const win = std.os.windows;

extern "kernel32" fn GetConsoleMode(console_handle: win.HANDLE, mode: *win.DWORD) callconv(.winapi) win.BOOL;
extern "kernel32" fn SetConsoleMode(in_hConsoleHandle: win.HANDLE, in_dwMode: win.DWORD) callconv(.winapi) win.BOOL;
const ENABLE_VIRTUAL_TERMINAL_PROCESSING: win.DWORD = 0x0004;

extern "kernel32" fn GetConsoleOutputCP() callconv(.winapi) win.UINT;
extern "kernel32" fn SetConsoleOutputCP(in_wCodePageID: win.UINT) callconv(.winapi) win.BOOL;
const CP_UTF8: win.UINT = 65001;

var original_output_codepage: win.UINT = 0;
var original_stdout_mode: win.DWORD = 0;
var original_stderr_mode: win.DWORD = 0;

fn init_windows_output_codepage() !void {
    original_output_codepage = GetConsoleOutputCP();
    if (SetConsoleOutputCP(CP_UTF8) == .FALSE) {
        switch (win.GetLastError()) {
            else => |err| return win.unexpectedError(err),
        }
    }
}

fn init_windows_console(io: std.Io, stream: std.Io.File, backup: *win.DWORD) !void {
    if (!try stream.isTty(io)) {
        return;
    }

    var mode: win.DWORD = undefined;
    if (GetConsoleMode(stream.handle, &mode) == .FALSE) {
        switch (win.GetLastError()) {
            else => |err| return win.unexpectedError(err),
        }
    }
    backup.* = mode;
    mode |= ENABLE_VIRTUAL_TERMINAL_PROCESSING;
    if (SetConsoleMode(stream.handle, mode) == .FALSE) {
        switch (win.GetLastError()) {
            else => |err| return win.unexpectedError(err),
        }
    }
}

pub fn init(io: std.Io) !void {
    if (builtin.target.os.tag == .windows) {
        try init_windows_output_codepage();
        try init_windows_console(io, std.Io.File.stdout(), &original_stdout_mode);
        try init_windows_console(io, std.Io.File.stderr(), &original_stderr_mode);
    }
}

pub fn deinit(io: std.Io) void {
    const out = std.Io.File.stdout();
    if (out.isTty(io) catch false) {
        var buf: [64]u8 = undefined;
        var w = out.writer(io, &buf);
        (Style{}).apply(&w.interface) catch {};
        w.interface.flush() catch {};
    }
    const err = std.Io.File.stderr();
    if (err.isTty(io) catch false) {
        var buf: [64]u8 = undefined;
        var w = err.writer(io, &buf);
        (Style{}).apply(&w.interface) catch {};
        w.interface.flush() catch {};
    }
    if (builtin.target.os.tag == .windows) {
        _ = SetConsoleOutputCP(original_output_codepage);
        _ = SetConsoleMode(out.handle, original_stdout_mode);
        _ = SetConsoleMode(err.handle, original_stderr_mode);
    }
}

pub const Style = struct {
    fg: Color = .default,
    bg: Color = .default,
    flags: Flag_Set = .{},

    pub const Color = enum(u8) {
        black = 0,
        red = 1,
        green = 2,
        yellow = 3,
        blue = 4,
        magenta = 5,
        cyan = 6,
        white = 7,
        bright_black = 8,
        bright_red = 9,
        bright_green = 10,
        bright_yellow = 11,
        bright_blue = 12,
        bright_magenta = 13,
        bright_cyan = 14,
        bright_white = 15,
        default,
    };

    pub const Flag_Set = std.EnumSet(Flag);
    pub const Flag = enum {
        bold,
        italic,
        underline,
        reverse,
        hidden,
        strikethrough,
        // Support for these attributes is less common:
        dimmed,
        blinking,
        overline,
    };

    pub fn with_flag(self: Style, flag: Flag) Style {
        var s = self;
        s.flags.insert(flag);
        return s;
    }

    pub fn with_flags(self: Style, flags: []const Flag) Style {
        var s = self;
        for (flags) |flag| {
            s.flags.insert(flag);
        }
        return s;
    }

    pub fn apply(self: Style, writer: *std.Io.Writer) !void {
        try writer.writeAll("\x1B[0");
        if (self.flags.contains(.bold)) try writer.writeAll(";1");
        if (self.flags.contains(.dimmed)) try writer.writeAll(";2");
        if (self.flags.contains(.italic)) try writer.writeAll(";3");
        if (self.flags.contains(.underline)) try writer.writeAll(";4");
        if (self.flags.contains(.blinking)) try writer.writeAll(";5");
        if (self.flags.contains(.reverse)) try writer.writeAll(";7");
        if (self.flags.contains(.hidden)) try writer.writeAll(";8");
        if (self.flags.contains(.strikethrough)) try writer.writeAll(";9");
        if (self.flags.contains(.overline)) try writer.writeAll(";53");
        switch (self.fg) {
            .black => try writer.writeAll(";30"),
            .red => try writer.writeAll(";31"),
            .green => try writer.writeAll(";32"),
            .yellow => try writer.writeAll(";33"),
            .blue => try writer.writeAll(";34"),
            .magenta => try writer.writeAll(";35"),
            .cyan => try writer.writeAll(";36"),
            .white => try writer.writeAll(";37"),
            .bright_black => try writer.writeAll(";90"),
            .bright_red => try writer.writeAll(";91"),
            .bright_green => try writer.writeAll(";92"),
            .bright_yellow => try writer.writeAll(";93"),
            .bright_blue => try writer.writeAll(";94"),
            .bright_magenta => try writer.writeAll(";95"),
            .bright_cyan => try writer.writeAll(";96"),
            .bright_white => try writer.writeAll(";97"),
            .default => {},
        }
        switch (self.bg) {
            .black => try writer.writeAll(";40"),
            .red => try writer.writeAll(";41"),
            .green => try writer.writeAll(";42"),
            .yellow => try writer.writeAll(";43"),
            .blue => try writer.writeAll(";44"),
            .magenta => try writer.writeAll(";45"),
            .cyan => try writer.writeAll(";46"),
            .white => try writer.writeAll(";47"),
            .bright_black => try writer.writeAll(";100"),
            .bright_red => try writer.writeAll(";101"),
            .bright_green => try writer.writeAll(";102"),
            .bright_yellow => try writer.writeAll(";103"),
            .bright_blue => try writer.writeAll(";104"),
            .bright_magenta => try writer.writeAll(";105"),
            .bright_cyan => try writer.writeAll(";106"),
            .bright_white => try writer.writeAll(";107"),
            .default => {},
        }
        try writer.writeByte('m');
    }
};

var current_stderr_style: Style = .{};
var current_stdout_style: Style = .{};

// Note when using this function, the style must *only* be changed using this function.
pub fn err_style(style: Style) !void {
    if (std.meta.eql(style, current_stderr_style)) return;
    try style.apply(std.Io.getStdErr());
    current_stderr_style = style;
}

// Note when using this function, the style must *only* be changed using this function.
pub fn out_style(style: Style) !void {
    if (std.meta.eql(style, current_stdout_style)) return;
    try style.apply(std.Io.getStdOut());
    current_stdout_style = style;
}

pub const Source_Span = struct {
    offset: usize,
    len: usize,
    style: Style = .{ .fg = .red },
    context_lines_above: u8 = 3,
    context_lines_below: u8 = 2,
    note: ?[]const u8 = null,
    note_style: Style = .{ .fg = .red },
};

pub const Print_Context_Options = struct {
    filename: ?[]const u8 = null,
    starting_line_number: usize = 1,
    min_omitted_lines: u8 = 3,
    enable_styling: bool = true,
    source_style: Style = .{},
    line_number_style: ?Style = .{ .fg = .bright_black },
    reset_style: ?Style = .{},
};

pub fn print_context(source: []const u8, spans: []const Source_Span, writer: *std.Io.Writer, comptime max_source_line_width: usize, options: Print_Context_Options) !void {
    defer if (options.enable_styling) {
        if (options.reset_style) |style| {
            style.apply(writer) catch {};
        }
    };

    var min_offset: usize = source.len;
    var max_offset: usize = 0;

    for (spans) |span| {
        const first = span.offset;
        const last = first + @max(1, span.len) - 1;
        if (first < min_offset) min_offset = first;
        if (last > max_offset) max_offset = last;
    }

    var first_line = options.starting_line_number;
    var first_line_offset: usize = 0;
    while (true) {
        var maybe_range: ?Line_Range = null;

        var line_iter = Line_Iterator{
            .source = source,
            .offset = first_line_offset,
            .line_number = first_line,
        };
        while (line_iter.next()) |line| {
            if (line.end < min_offset) continue;
            if (line.begin > max_offset) break;

            for (spans) |span| {
                if (!line.contains(span)) continue;

                maybe_range = Line_Range.init(span, line.num, maybe_range, options);
            }
        }

        if (maybe_range) |range| {
            const line_number_width = std.math.log10_int(range.last) + 1;

            var next_line: ?Line = null;

            line_iter = Line_Iterator{
                .source = source,
                .offset = first_line_offset,
                .line_number = first_line,
            };
            while (line_iter.next()) |line| {
                if (line.num < range.first) continue;
                if (line.num > range.last) {
                    next_line = line;
                    break;
                }

                var line_style_buf: [max_source_line_width]Style = @splat(options.source_style);

                for (spans) |span| {
                    if (!line.contains(span)) continue;

                    const span_end = span.offset + span.len;
                    const span_line_begin = if (span.offset <= line.begin) 0 else span.offset - line.begin;
                    var span_line_end = if (span_end >= line.end) line.end - line.begin else span_end - line.begin;

                    if (span_line_end > line_style_buf.len) {
                        span_line_end = line_style_buf.len;
                    }

                    if (span_line_end > span_line_begin) {
                        @memset(line_style_buf[span_line_begin..span_line_end], span.style);
                    }
                }

                try print_source_line(source, line, line_number_width, &line_style_buf, writer, options);
            }

            span_loop: for (spans) |span| {
                if (span.offset < first_line_offset) continue :span_loop;
                if (span.note) |_| {
                    var line_number = first_line;
                    var start_of_line = first_line_offset;
                    for (source[first_line_offset..span.offset], first_line_offset..) |ch, offset| {
                        if (ch == '\n') {
                            line_number += 1;
                            start_of_line = offset + 1;
                            if (line_number > range.last) continue :span_loop;
                        }
                    }

                    try print_note(line_number, line_number_width, start_of_line, span, writer, options);
                }
            }

            if (next_line) |line| {
                first_line = line.num;
                first_line_offset = line.begin;
            } else {
                return;
            }
        } else return;
    }
}

pub fn print_note(line_number: usize, line_number_width: u8, start_of_line: usize, span: Source_Span, writer: *std.Io.Writer, options: Print_Context_Options) !void {
    var line_number_buf: [16]u8 = undefined;
    var line_number_writer = std.Io.Writer.fixed(&line_number_buf);
    try line_number_writer.print("{d}", .{line_number});
    const line_number_text = line_number_writer.buffered();

    if (options.enable_styling) {
        try span.note_style.apply(writer);
    }

    const column_number = 1 + span.offset - start_of_line;

    const note = span.note.?;
    var iter = Line_Iterator{
        .source = note,
        .offset = 0,
        .line_number = 1,
    };
    while (iter.next()) |line| {
        if (line.num == 1) {
            if (line_number_text.len < line_number_width) {
                try writer.splatByteAll(' ', line_number_width - line_number_text.len);
            }

            if (options.filename) |filename| {
                try writer.writeAll(filename);
                try writer.writeByte(':');
            }
            try writer.print("{s}:{:<3}  {s}\n", .{ line_number_text, column_number, note[line.begin..line.end] });
        } else {
            if (options.filename) |filename| {
                try writer.splatByteAll(' ', filename.len + 1);
            }
            try writer.splatByteAll(' ', line_number_width + 6);
            try writer.writeAll(note[line.begin..line.end]);
            try writer.writeByte('\n');
        }
    }
}

pub fn print_source_line(source: []const u8, line: Line, line_number_width: u8, line_style_buf: []const Style, writer: *std.Io.Writer, options: Print_Context_Options) !void {
    if (options.line_number_style) |style| {
        var line_number_buf: [16]u8 = undefined;
        var line_number_writer = std.Io.Writer.fixed(&line_number_buf);
        try line_number_writer.print("{d}", .{line.num});
        const line_number = line_number_writer.buffered();

        if (options.enable_styling) {
            try style.apply(writer);
        }

        if (line_number.len < line_number_width) {
            try writer.splatByteAll(' ', line_number_width - line_number.len);
        }

        try writer.writeAll(line_number);
        try writer.writeAll(" │");
    }

    const text = source[line.begin..line.end];
    const styles = if (line_style_buf.len > text.len) line_style_buf[0..text.len] else line_style_buf;

    if (options.enable_styling) {
        var begin: usize = 0;
        style_span: while (begin < styles.len) {
            const style = styles[begin];
            try style.apply(writer);

            var i: usize = begin + 1;
            while (i < styles.len) : (i += 1) {
                if (!std.meta.eql(styles[i], style)) {
                    try writer.writeAll(text[begin..i]);
                    begin = i;
                    continue :style_span;
                }
            } else {
                try writer.writeAll(text[begin..styles.len]);
                begin = styles.len;
            }
        }
    } else {
        try writer.writeAll(text[0..styles.len]);
    }

    if (text.len > line_style_buf.len) {
        if (options.enable_styling) {
            if (options.line_number_style) |style| {
                try style.apply(writer);
            } else {
                try options.source_style.apply(writer);
            }
        }
        try writer.writeAll("...");
    }

    try writer.writeByte('\n');
}

const Line_Range = struct {
    first: usize,
    last: usize,

    pub fn init(span: Source_Span, line_number: usize, maybe_merge_range: ?Line_Range, options: Print_Context_Options) Line_Range {
        var range = Line_Range{
            .first = options.starting_line_number,
            .last = line_number + span.context_lines_below,
        };

        if (options.starting_line_number + span.context_lines_above < line_number) {
            range.first = line_number - span.context_lines_above;
        }

        if (maybe_merge_range) |other| {
            const merge_limit = other.last + options.min_omitted_lines;
            if (range.first < merge_limit) {
                range.first = other.first;
            } else {
                return other;
            }
        }

        return range;
    }
};

const Line = struct {
    begin: usize,
    end: usize,
    terminator_end: usize,
    num: usize,

    pub fn contains(self: Line, span: Source_Span) bool {
        if (span.offset >= self.terminator_end) {
            return self.end == self.terminator_end;
        }
        const span_end = span.offset + span.len;
        if (span_end <= self.begin) return false;
        return true;
    }
};

const Line_Iterator = struct {
    source: []const u8,
    offset: ?usize,
    line_number: usize,

    pub fn next(self: *Line_Iterator) ?Line {
        var line = Line{
            .begin = self.offset orelse return null,
            .terminator_end = undefined,
            .end = undefined,
            .num = self.line_number,
        };

        self.line_number = line.num + 1;

        if (std.mem.indexOfScalarPos(u8, self.source, line.begin, '\n')) |lf_offset| {
            line.end = lf_offset;
            line.terminator_end = lf_offset + 1;
            self.offset = lf_offset + 1;
            if (lf_offset > line.begin and self.source[lf_offset - 1] == '\r') {
                line.end -= 1;
                line.terminator_end += 1;
            }
        } else {
            self.offset = null;
            line.end = self.source.len;
            line.terminator_end = line.end;
        }

        return line;
    }
};
