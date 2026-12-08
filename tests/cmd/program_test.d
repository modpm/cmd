module cmd.program_test;

import core.exception : AssertError;
import std.exception : collectException;

import fluent.asserts;

import cmd.command;
import cmd.flag;
import cmd.program;
import cmd.test_support;

@("Require a version string before registering a version flag")
unittest {
    expect({ new Program("app").versionOption("--version", "d"); }).to.throwException!AssertError;
    expect({ new Program("app").versionOption(new Flag(null, "version", "d")); }).to.throwException!AssertError;
}

@("Print the version and return success")
unittest {
    auto program = new Program("app").versionString("1.0.0");
    expect(captureStdout({ expect(program.printVersion()).to.equal(0); })).to.equal("1.0.0\n");
}

@("Reject printing an unset version")
unittest {
    expect({ new Program("app").printVersion(); }).to.throwException!AssertError;
}

@("Register a version flag alongside existing flags")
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

@("Reject a second help flag registration")
unittest {
    auto program = new Program("app").helpOption("--help", "d");
    expect({ program.helpOption("--assist", "d"); }).to.throwException!AssertError;
}

@("Reject a second version flag registration")
unittest {
    auto program = new Program("app").versionString("1").versionOption("--version", "d");
    expect({ program.versionOption("--release", "d"); }).to.throwException!AssertError;
}

@("Reject a help flag colliding with a local flag")
unittest {
    auto program = new Program("app").option("--help", "d");
    expect({ program.helpOption("--help", "d"); }).to.throwException!AssertError;
}

@("Reject a version flag colliding with a local option")
unittest {
    auto program = new Program("app").versionString("1").option("--version <value>", "d");
    expect({ program.versionOption("--version", "d"); }).to.throwException!AssertError;
}

@("Report an existing descendant long option in a help collision")
unittest {
    auto child = new Command("sub").option("--x <n>", "d");
    auto program = new Program("app").command(child);
    auto failure = collectException!AssertError(program.helpOption("-x", "d"));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '--x' already exists");
}

@("Report an existing descendant short flag in a version collision")
unittest {
    auto child = new Command("sub").option("-x", "d");
    auto program = new Program("app").versionString("1").command(child);
    auto failure = collectException!AssertError(program.versionOption("--x", "d"));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '-x' already exists");
}

@("Report an existing global help flag in a descendant collision")
unittest {
    auto program = new Program("app").helpOption("--x", "d");
    auto child = new Command("sub");
    program.add(child);
    auto failure = collectException!AssertError(child.option("-x <n>", "d"));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '--x' already exists");
}

@("Reject a version flag colliding with the help flag")
unittest {
    auto program = new Program("app").versionString("1").helpOption("-h, --help", "d");
    expect({ program.versionOption("-h, --version", "d"); }).to.throwException!AssertError;
}

@("Reject a help flag colliding with the version flag")
unittest {
    auto program = new Program("app").versionString("1").versionOption("-v, --version", "d");
    expect({ program.helpOption("-h, --version", "d"); }).to.throwException!AssertError;
}

@("Reject descendant options colliding with global help")
unittest {
    auto program = new Program("app").helpOption("-h, --help", "d");
    auto child = new Command("sub");
    program.add(child);
    expect({ child.option("-h, --host <name>", "d"); }).to.throwException!AssertError;
}

@("Reject descendant flags colliding with global version")
unittest {
    auto program = new Program("app").versionString("1").versionOption("-v, --version", "d");
    auto child = new Command("sub");
    program.add(child);
    expect({ child.option("-x, --version", "d"); }).to.throwException!AssertError;
}

@("Reject attaching a child with a help flag collision")
unittest {
    auto program = new Program("app").helpOption("-h, --help", "d");
    auto child = new Command("sub").option("-h, --host <name>", "d");
    auto failure = collectException!AssertError(program.add(child));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '-h' already exists");
}

@("Reject attaching a subtree with a version flag collision")
unittest {
    auto program = new Program("app").versionString("1").versionOption("-v, --version", "d");
    auto leaf = new Command("leaf").option("-x, --version", "d");
    auto child = new Command("sub").command(leaf);
    auto failure = collectException!AssertError(program.add(child));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '--version' already exists");
}

@("Report an existing global short flag when attaching a conflicting long option")
unittest {
    auto program = new Program("app").helpOption("-x", "d");
    auto child = new Command("sub").option("--x <n>", "d");
    auto failure = collectException!AssertError(program.add(child));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '-x' already exists");
}

@("Report an existing global long flag when attaching a conflicting short flag")
unittest {
    auto program = new Program("app").versionString("1").versionOption("--x", "d");
    auto child = new Command("sub").option("-x", "d");
    auto failure = collectException!AssertError(program.add(child));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '--x' already exists");
}

@("Reject registering help after a conflicting child option")
unittest {
    auto child = new Command("sub").option("-h, --host <name>", "d");
    auto program = new Program("app").command(child);
    expect({ program.helpOption("-h, --help", "d"); }).to.throwException!AssertError;
}

@("Reject registering version after a conflicting descendant option")
unittest {
    auto leaf = new Command("leaf").option("-x, --version", "d");
    auto child = new Command("sub").command(leaf);
    auto program = new Program("app").versionString("1").command(child);
    expect({ program.versionOption("-v, --version", "d"); }).to.throwException!AssertError;
}

@("Allow sibling commands to reuse non-global option names")
unittest {
    auto program = new Program("app").helpOption("-h, --help", "d");
    program.command(new Command("first").option("-x, --target", "d"));
    expect({ program.command(new Command("second").option("-x, --target <name>", "d")); })
        .to.not.throwException!AssertError;
}

@("Reject global help name collisions containing leading hyphens")
unittest {
    auto program = new Program("app").versionString("1").helpOption("---help", "d");
    expect({ program.versionOption("---help", "d"); }).to.throwException!AssertError;
    expect({ program.option("---help <n>", "d"); }).to.throwException!AssertError;

    auto child = new Command("sub");
    program.add(child);
    expect({ child.option("---help", "d"); }).to.throwException!AssertError;
    expect({ child.option("---help <n>", "d"); }).to.throwException!AssertError;
}

@("Reject attaching a subtree with a hyphen-prefixed global version collision")
unittest {
    auto program = new Program("app").versionString("1").versionOption("---version", "d");
    auto leaf = new Command("leaf").option("---version <n>", "d");
    auto child = new Command("sub").command(leaf);
    auto failure = collectException!AssertError(program.add(child));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '---version' already exists");
}

@("Reject global registration against existing hyphen-prefixed descendant names")
unittest {
    auto leaf = new Command("leaf").option("---version <n>", "d").option("---help", "d");
    auto child = new Command("sub").command(leaf);
    auto program = new Program("app").versionString("1").command(child);
    expect({ program.versionOption("---version", "d"); }).to.throwException!AssertError;
    expect({ program.helpOption("---help", "d"); }).to.throwException!AssertError;
    expect({ program.versionOption("--version", "d"); }).to.not.throwException!AssertError;
    expect({ program.helpOption("--help", "d"); }).to.not.throwException!AssertError;
}

@("Reject negatable global help and version flags")
unittest {
    expect({ new Program("app").helpOption("--[no-]help", "Help"); }).to.throwException!AssertError;
    expect({ new Program("app").versionString("1").versionOption("--[no-]version", "Version"); })
        .to.throwException!AssertError;
}

@("Detect global collisions with negative flag forms in either registration order")
unittest {
    auto program = new Program("app").helpOption("--no-adopt", "Help");
    auto child = new Command("sub").option("--[no-]adopt", "Adopt");
    auto failure = collectException!AssertError(program.command(child));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '--no-adopt' already exists");

    auto attached = new Command("sub");
    program.command(attached);
    expect({ attached.option("--[no-]adopt", "Adopt"); }).to.throwException!AssertError;

    auto reversed = new Program("app").command(new Command("sub").option("--[no-]adopt", "Adopt"));
    failure = collectException!AssertError(reversed.helpOption("--no-adopt", "Help"));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '--no-adopt' already exists");
}
