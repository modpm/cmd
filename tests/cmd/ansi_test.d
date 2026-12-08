module cmd.ansi_test;

import std.process : environment;

import fluent.asserts;

import cmd.ansi;

@("Preserve text without ANSI sequences")
unittest {
    expect(stripAnsi("")).to.equal("");
    expect(stripAnsi("plain text")).to.equal("plain text");
    expect(stripAnsi("line one\nline two\n")).to.equal("line one\nline two\n");
    expect(stripAnsi("héllo wörld 日本語")).to.equal("héllo wörld 日本語");
}

@("Strip basic and nested text styles")
unittest {
    expect(stripAnsi(bold("x"))).to.equal("x");
    expect(stripAnsi(dim("x"))).to.equal("x");
    expect(stripAnsi(brightBlack("x"))).to.equal("x");
    expect(stripAnsi(bold(dim(brightBlack("x"))))).to.equal("x");
    expect(stripAnsi("a" ~ bold("b") ~ "c" ~ dim("d") ~ "e")).to.equal("abcde");
    expect(stripAnsi(bold("héllo"))).to.equal("héllo");
}

@("Strip SGR colour sequences")
unittest {
    expect(stripAnsi("\x1B[1;31mred\x1B[0m")).to.equal("red");
    expect(stripAnsi("\x1B[38;5;200mpink\x1B[0m")).to.equal("pink");
    expect(stripAnsi("\x1B[38:2:255:0:0mred\x1B[0m")).to.equal("red");
    expect(stripAnsi("\x1B[mx")).to.equal("x");
    expect(stripAnsi("\x1B[31munterminated")).to.equal("unterminated");
}

@("Strip terminal control sequences")
unittest {
    expect(stripAnsi("\x1B[2Jx\x1B[H")).to.equal("x");
    expect(stripAnsi("\x1B[?25lx\x1B[?25h")).to.equal("x");
    expect(stripAnsi("\x1B[10;20Hx")).to.equal("x");
}

@("Strip hyperlinks while preserving link text")
unittest {
    expect(stripAnsi(link("docs", "https://example.com"))).to.equal("docs");
    expect(stripAnsi("see " ~ link("docs", "https://example.com") ~ " now")).to.equal("see docs now");
    expect(stripAnsi(link("a", "1") ~ " " ~ link("b", "2"))).to.equal("a b");
    expect(stripAnsi(link("a\nb", "u"))).to.equal("a\nb");
    expect(stripAnsi(link("", "u"))).to.equal("");
    expect(stripAnsi(link("t", ""))).to.equal("t");
}

@("Strip escape sequences while preserving incomplete escapes")
unittest {
    expect(stripAnsi("a\x1BOPb")).to.equal("ab");
    expect(stripAnsi("x\x1Bcy")).to.equal("xy");
    expect(stripAnsi("abc\x1B")).to.equal("abc\x1B");
}

@("Strip mixed formatting idempotently")
unittest {
    auto text = "Usage: " ~ bold("app") ~ " " ~ link("docs", "https://example.com") ~ dim("!");
    expect(stripAnsi(text)).to.equal("Usage: app docs!");
    expect(stripAnsi(stripAnsi(text))).to.equal(stripAnsi(text));
}

@("Use dim text for bright black when NO_COLOR is set")
unittest {
    environment["NO_COLOR"] = "1";
    scope (exit)
        environment.remove("NO_COLOR");
    expect(brightBlack("x")).to.equal("\x1B[2mx\x1B[0m");
    expect(bold("x")).to.equal("\x1B[1mx\x1B[0m");
    expect(dim("x")).to.equal("\x1B[2mx\x1B[0m");
}

@("Use bright black when NO_COLOR is empty")
unittest {
    environment["NO_COLOR"] = "";
    scope (exit)
        environment.remove("NO_COLOR");
    expect(brightBlack("x")).to.equal("\x1B[90mx\x1B[0m");
}
