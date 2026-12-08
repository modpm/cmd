module cmd.program_test;

import core.exception : AssertError;
import std.exception : collectException;

import fluent.asserts;

import cmd.command;
import cmd.flag;
import cmd.program;
import cmd.test_support;

unittest {
    expect({ new Program("app").versionOption("--version", "d"); }).to.throwException!AssertError;
    expect({ new Program("app").versionOption(new Flag(null, "version", "d")); }).to.throwException!AssertError;
}

unittest {
    auto program = new Program("app").versionString("1.0.0");
    expect(captureStdout({ expect(program.printVersion()).to.equal(0); })).to.equal("1.0.0\n");
}

unittest {
    expect({ new Program("app").printVersion(); }).to.throwException!AssertError;
}

unittest {
    auto program = new TestProgram("app").versionString("1.0.0").option("-v, --verbose", "d");
    program.versionOption("--version", "d");
    program.helpOption("-h, --help", "d");

    auto none = parseOk(program);
    expect(none.program is program).to.equal(true);
    expect(none.command is program).to.equal(true);
    expect(none.hasFlag("version")).to.equal(false);
    expect(none.hasFlag("help")).to.equal(false);
    expect(none.hasFlag("verbose")).to.equal(false);

    expect(parseOk(program, "-v").hasFlag("verbose")).to.equal(true);
}

unittest {
    auto program = new Program("app").helpOption("--help", "d");
    expect({ program.helpOption("--assist", "d"); }).to.throwException!AssertError;
}

unittest {
    auto program = new Program("app").versionString("1").versionOption("--version", "d");
    expect({ program.versionOption("--release", "d"); }).to.throwException!AssertError;
}

unittest {
    auto program = new Program("app").option("--help", "d");
    expect({ program.helpOption("--help", "d"); }).to.throwException!AssertError;
}

unittest {
    auto program = new Program("app").versionString("1").option("--version <value>", "d");
    expect({ program.versionOption("--version", "d"); }).to.throwException!AssertError;
}

unittest {
    auto child = new Command("sub").option("--x <n>", "d");
    auto program = new Program("app").command(child);
    auto failure = collectException!AssertError(program.helpOption("-x", "d"));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '--x' already exists");
}

unittest {
    auto child = new Command("sub").option("-x", "d");
    auto program = new Program("app").versionString("1").command(child);
    auto failure = collectException!AssertError(program.versionOption("--x", "d"));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '-x' already exists");
}

unittest {
    auto program = new Program("app").helpOption("--x", "d");
    auto child = new Command("sub");
    program.add(child);
    auto failure = collectException!AssertError(child.option("-x <n>", "d"));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '--x' already exists");
}

unittest {
    auto program = new Program("app").versionString("1").helpOption("-h, --help", "d");
    expect({ program.versionOption("-h, --version", "d"); }).to.throwException!AssertError;
}

unittest {
    auto program = new Program("app").versionString("1").versionOption("-v, --version", "d");
    expect({ program.helpOption("-h, --version", "d"); }).to.throwException!AssertError;
}

unittest {
    auto program = new Program("app").helpOption("-h, --help", "d");
    auto child = new Command("sub");
    program.add(child);
    expect({ child.option("-h, --host <name>", "d"); }).to.throwException!AssertError;
}

unittest {
    auto program = new Program("app").versionString("1").versionOption("-v, --version", "d");
    auto child = new Command("sub");
    program.add(child);
    expect({ child.option("-x, --version", "d"); }).to.throwException!AssertError;
}

unittest {
    auto program = new Program("app").helpOption("-h, --help", "d");
    auto child = new Command("sub").option("-h, --host <name>", "d");
    expect({ program.add(child); }).to.throwException!AssertError;
}

unittest {
    auto program = new Program("app").versionString("1").versionOption("-v, --version", "d");
    auto leaf = new Command("leaf").option("-x, --version", "d");
    auto child = new Command("sub").command(leaf);
    expect({ program.add(child); }).to.throwException!AssertError;
}

unittest {
    auto child = new Command("sub").option("-h, --host <name>", "d");
    auto program = new Program("app").command(child);
    expect({ program.helpOption("-h, --help", "d"); }).to.throwException!AssertError;
}

unittest {
    auto leaf = new Command("leaf").option("-x, --version", "d");
    auto child = new Command("sub").command(leaf);
    auto program = new Program("app").versionString("1").command(child);
    expect({ program.versionOption("-v, --version", "d"); }).to.throwException!AssertError;
}

unittest {
    auto program = new Program("app").helpOption("-h, --help", "d");
    program.command(new Command("first").option("-x, --target", "d"));
    expect({ program.command(new Command("second").option("-x, --target <name>", "d")); })
        .to.not.throwException!AssertError;
}

unittest {
    auto program = new Program("app").versionString("1").helpOption("---help", "d");
    expect({ program.versionOption("---help", "d"); }).to.throwException!AssertError;
    expect({ program.option("---help <n>", "d"); }).to.throwException!AssertError;

    auto child = new Command("sub");
    program.add(child);
    expect({ child.option("---help", "d"); }).to.throwException!AssertError;
    expect({ child.option("---help <n>", "d"); }).to.throwException!AssertError;
}

unittest {
    auto program = new Program("app").versionString("1").versionOption("---version", "d");
    auto leaf = new Command("leaf").option("---version <n>", "d");
    auto child = new Command("sub").command(leaf);
    expect({ program.add(child); }).to.throwException!AssertError;
}

unittest {
    auto leaf = new Command("leaf").option("---version <n>", "d").option("---help", "d");
    auto child = new Command("sub").command(leaf);
    auto program = new Program("app").versionString("1").command(child);
    expect({ program.versionOption("---version", "d"); }).to.throwException!AssertError;
    expect({ program.helpOption("---help", "d"); }).to.throwException!AssertError;
    expect({ program.versionOption("--version", "d"); }).to.not.throwException!AssertError;
    expect({ program.helpOption("--help", "d"); }).to.not.throwException!AssertError;
}
