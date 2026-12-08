module cmd.command_test;

import core.exception : AssertError;
import std.exception : collectException;

import fluent.asserts;

import cmd.argument;
import cmd.command;
import cmd.flag;
import cmd.option;
import cmd.parsed_args;
import cmd.program;
import cmd.test_support;

@("Reject empty command and program names")
unittest {
    expect({ new Command(""); }).to.throwException!AssertError;
    expect({ new Program(""); }).to.throwException!AssertError;
}

@("Include the program in its own command chain")
unittest {
    auto program = new Program("app");
    expect(program.chain.length).to.equal(1);
    expect(program.chain[0] is program).to.equal(true);
}

@("Attach a child and initialise its command chain")
unittest {
    auto program = new Program("app");
    auto child = new Command("child");
    expect(child.chain).to.beNull;
    expect(program.add(child) is program).to.equal(true);
    expect(child.chain.length).to.equal(2);
    expect(child.chain[0] is program).to.equal(true);
    expect(child.chain[1] is child).to.equal(true);
}

@("Return the parent when registering a subcommand")
unittest {
    auto program = new Program("app");
    auto child = new Command("child");
    expect(program.command(child) is program).to.equal(true);
    expect(child.chain.length).to.equal(2);
}

@("Build command chains through successive registration")
unittest {
    auto program = new Program("app");
    auto a = new Command("a");
    program.add(a);
    auto b = new Command("b");
    a.add(b);
    auto c = new Command("c");
    b.add(c);
    expect(b.chain.length).to.equal(3);
    expect(b.chain[0] is program).to.equal(true);
    expect(b.chain[1] is a).to.equal(true);
    expect(b.chain[2] is b).to.equal(true);
    expect(c.chain.length).to.equal(4);
    expect(c.chain[3] is c).to.equal(true);
}

@("Update chains when attaching a prebuilt subtree")
unittest {
    auto program = new Program("app");
    auto a = new Command("a");
    auto b = new Command("b");
    a.add(b);
    program.add(a);
    expect(a.chain.length).to.equal(2);
    expect(b.chain.length).to.equal(3);
    expect(b.chain[0] is program).to.equal(true);
    expect(b.chain[1] is a).to.equal(true);
    expect(b.chain[2] is b).to.equal(true);
}

@("Reject duplicate subcommand names and instances")
unittest {
    auto program = new Program("app");
    auto child = new Command("child");
    program.add(child);
    expect({ program.add(child); }).to.throwException!AssertError;
    expect({ program.add(new Command("child")); }).to.throwException!AssertError;
    expect({ program.add(new Command("other")); }).to.not.throwException!AssertError;
}

@("Reject subcommands already owned by another parent")
unittest {
    auto other = new Program("other");
    auto child = new Command("child");
    other.add(child);
    auto program = new Program("app");
    expect({ program.add(child); }).to.throwException!AssertError;
}

@("Reject a command as its own child")
unittest {
    auto command = new Command("c");
    expect({ command.add(command); }).to.throwException!AssertError;
}

@("Reject a cycle between two commands")
unittest {
    auto a = new Command("a");
    auto b = new Command("b");
    a.add(b);
    expect({ b.add(a); }).to.throwException!AssertError;
}

@("Reject a cycle through deeper descendants")
unittest {
    auto a = new Command("a");
    auto b = new Command("b");
    auto c = new Command("c");
    a.add(b);
    b.add(c);
    expect({ c.add(a); }).to.throwException!AssertError;
}

@("Reject mixing positional arguments and subcommands")
unittest {
    auto command = new Command("c").argument("<a>", "d");
    expect({ command.add(new Command("sub")); }).to.throwException!AssertError;

    auto holder = new Command("h");
    holder.add(new Command("sub"));
    expect({ holder.argument("<a>", "d"); }).to.throwException!AssertError;
    expect({ holder.add(Argument.fromString("<a>", "d")); }).to.throwException!AssertError;
}

@("Reject duplicate argument names")
unittest {
    auto command = new Command("c").argument("<a>", "d");
    expect({ command.argument("<a>", "d"); }).to.throwException!AssertError;
    expect({ command.argument("[a]", "d"); }).to.throwException!AssertError;
    expect({ command.argument("<b>", "d"); }).to.not.throwException!AssertError;
}

@("Reject arguments following a variadic argument")
unittest {
    auto command = new Command("c").argument("[ids:int...]", "Ids");
    expect({ command.argument("<name>", "Name"); }).to.throwException!AssertError;
}

@("Reject invalid argument format strings")
unittest {
    auto command = new Command("c");
    expect({ command.argument("a", "d"); }).to.throwException!AssertError;
    expect({ command.argument("<a", "d"); }).to.throwException!AssertError;
    expect({ command.argument("<a>", "d", "x"); }).to.throwException!AssertError;
}

@("Preserve program subtype and definition identity with object builders")
unittest {
    auto program = new TestProgram("app");
    auto option = new Option("o", "output", "file", "Output", true);
    auto flag = new Flag("v", "verbose", "Verbose");
    auto argument = new Argument("input", true, false, "Input");

    TestProgram withOption = program.option(option);
    TestProgram withFlag = withOption.flag(flag);
    TestProgram withArgument = withFlag.argument(argument);
    expect(withOption is program).to.equal(true);
    expect(withFlag is program).to.equal(true);
    expect(withArgument is program).to.equal(true);
    expect(program.options[0] is option).to.equal(true);
    expect(program.flags[0] is flag).to.equal(true);
    expect(program.arguments[0] is argument).to.equal(true);

    auto parsed = parseOk(program, "--output", "out.txt", "-v", "in.txt");
    expect(parsed.option("output")).to.equal("out.txt");
    expect(parsed.flag("verbose")).to.equal(1);
    expect(parsed.argument("input")).to.equal("in.txt");
}

@("Preserve command subtype and definition identity with object builders")
unittest {
    auto command = new TestCommand("sub");
    auto option = new Option("o", "output", "file", "Output", true);
    auto flag = new Flag("v", "verbose", "Verbose");
    auto argument = new Argument("input", true, false, "Input");

    TestCommand withOption = command.option(option);
    TestCommand withFlag = withOption.flag(flag);
    TestCommand withArgument = withFlag.argument(argument);
    expect(withOption is command).to.equal(true);
    expect(withFlag is command).to.equal(true);
    expect(withArgument is command).to.equal(true);
    expect(command.options[0] is option).to.equal(true);
    expect(command.flags[0] is flag).to.equal(true);
    expect(command.arguments[0] is argument).to.equal(true);

    auto program = new TestProgram("app").command(command);
    auto parsed = parseOk(program, "sub", "-o", "out.txt", "--verbose", "in.txt");
    expect(parsed.command is command).to.equal(true);
    expect(parsed.option("output")).to.equal("out.txt");
    expect(parsed.flag("verbose")).to.equal(1);
    expect(parsed.argument("input")).to.equal("in.txt");
}

@("Reject local name collisions with object builders")
unittest {
    auto command = new Command("c")
        .option(new Option("o", "output", "file", "Output", true))
        .flag(new Flag("v", "verbose", "Verbose"));
    expect({ command.option(new Option("o", "other", "file", "Other", true)); }).to.throwException!AssertError;
    expect({ command.option(new Option("x", "verbose", "value", "Other", true)); }).to.throwException!AssertError;
    expect({ command.flag(new Flag("v", "other", "Other")); }).to.throwException!AssertError;
    expect({ command.flag(new Flag("x", "output", "Other")); }).to.throwException!AssertError;
}

@("Reject global help collisions with object builders")
unittest {
    auto command = new Command("c");
    auto program = new Program("app").helpOption("-h, --help", "Help").command(command);
    expect({ command.option(new Option("h", "host", "name", "Host", true)); }).to.throwException!AssertError;
    expect({ command.flag(new Flag("x", "help", "Other")); }).to.throwException!AssertError;
}

@("Enforce argument constraints with object builders")
unittest {
    auto command = new Command("c").argument(new Argument("input", true, false, "Input"));
    expect({ command.argument(new Argument("input", false, false, "Other")); }).to.throwException!AssertError;
    command.argument(new Argument("extra", false, true, "Extra"));
    expect({ command.argument(new Argument("last", false, false, "Last")); }).to.throwException!AssertError;

    auto parent = new Command("parent").command(new Command("child"));
    expect({ parent.argument(new Argument("input", true, false, "Input")); }).to.throwException!AssertError;
}

@("Reject duplicate short option names")
unittest {
    auto command = new Command("c").option("-t, --target <n>", "d");
    expect({ command.option("-t, --other <n>", "d"); }).to.throwException!AssertError;
    expect({ command.option("-x, --target <n>", "d"); }).to.throwException!AssertError;
    expect({ command.option("-t, --target <n>", "d"); }).to.throwException!AssertError;
    expect({ command.option("-x, --other <n>", "d"); }).to.not.throwException!AssertError;
}

@("Reject duplicate long option names")
unittest {
    auto command = new Command("c").option("--target <n>", "d");
    expect({ command.option("--target [n]", "d"); }).to.throwException!AssertError;
    expect({ command.option("--other <n>", "d"); }).to.not.throwException!AssertError;
    expect({ command.option("--another <n>", "d"); }).to.not.throwException!AssertError;
}

@("Reject duplicate short flag names")
unittest {
    auto command = new Command("c").option("-v, --verbose", "d");
    expect({ command.option("-v, --other", "d"); }).to.throwException!AssertError;
    expect({ command.option("-x, --verbose", "d"); }).to.throwException!AssertError;
    expect({ command.option("-v, --verbose", "d"); }).to.throwException!AssertError;
    expect({ command.option("-x, --other", "d"); }).to.not.throwException!AssertError;
}

@("Reject duplicate long flag names")
unittest {
    auto command = new Command("c").option("--verbose", "d");
    expect({ command.option("--verbose", "d"); }).to.throwException!AssertError;
}

@("Reject an option sharing a short flag name")
unittest {
    auto command = new Command("c").option("-t, --target", "d");
    expect({ command.option("-t, --other <n>", "d"); }).to.throwException!AssertError;
}

@("Reject an option sharing a long flag name")
unittest {
    auto command = new Command("c").option("-t, --target", "d");
    expect({ command.option("-x, --target <n>", "d"); }).to.throwException!AssertError;
}

@("Reject a flag sharing a short option name")
unittest {
    auto command = new Command("c").option("-t, --target <n>", "d");
    expect({ command.option("-t, --other", "d"); }).to.throwException!AssertError;
}

@("Reject a flag sharing a long option name")
unittest {
    auto command = new Command("c").option("-t, --target <n>", "d");
    expect({ command.option("-x, --target", "d"); }).to.throwException!AssertError;
}

@("Report the existing short flag in a cross-prefix collision")
unittest {
    auto command = new Command("c").option("-x", "d");
    auto failure = collectException!AssertError(command.option("--x <n>", "d"));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '-x' already exists");
}

@("Report the existing long option in a cross-prefix collision")
unittest {
    auto command = new Command("c").option("--x <n>", "d");
    auto failure = collectException!AssertError(command.option("-x", "d"));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '--x' already exists");
}

@("Reject duplicate options with leading hyphens in long names")
unittest {
    auto command = new Command("c").option("---target <n>", "d");
    expect({ command.option("---target [n]", "d"); }).to.throwException!AssertError;
    expect({ command.option("---target", "d"); }).to.throwException!AssertError;
}

@("Reject duplicate flags with leading hyphens in long names")
unittest {
    auto command = new Command("c").option("---target", "d");
    expect({ command.option("---target", "d"); }).to.throwException!AssertError;
    expect({ command.option("---target <n>", "d"); }).to.throwException!AssertError;
}

@("Distinguish long names containing leading hyphens")
unittest {
    auto program = new TestProgram("app")
        .option("--target", "d")
        .option("---target", "d")
        .option("----target <n>", "d");
    auto parsed = parseOk(program, "--target", "---target", "----target=one");
    expect(parsed.flag("--target")).to.equal(1);
    expect(parsed.flag("---target")).to.equal(1);
    expect(parsed.option("----target")).to.equal("one");
}

@("Accept non-conflicting flag and option names")
unittest {
    auto command = new Command("c").option("-v, --verbose", "d");
    expect({ command.option("-t, --target <n>", "d"); }).to.not.throwException!AssertError;
}

@("Reject a default for a required option")
unittest {
    auto command = new Command("c");
    expect({ command.option("-t, --target <n>", "d", "x"); }).to.throwException!AssertError;
}

@("Resolve command names within the hierarchy")
unittest {
    auto program = new Program("app");
    auto a = new Command("a");
    program.add(a);
    auto b = new Command("b");
    a.add(b);
    auto c = new Command("c");
    b.add(c);

    expect(program.findCommand("a") is a).to.equal(true);
    expect(program.findCommand("b") is null).to.equal(true);
    expect(program.findCommand("c") is null).to.equal(true);
    expect(program.findCommand("app") is null).to.equal(true);
    expect(program.findCommand("missing") is null).to.equal(true);
    expect(a.findCommand("b") is b).to.equal(true);
    expect(a.findCommand("c") is null).to.equal(true);
    expect(c.findCommand("a") is null).to.equal(true);
}

@("Resolve commands relative to an explicit root")
unittest {
    auto program = new Program("app");
    auto a = new Command("a");
    program.add(a);
    auto b = new Command("b");
    a.add(b);
    auto c = new Command("c");
    b.add(c);

    expect(program.findCommand("app", program) is program).to.equal(true);
    expect(program.findCommand("a", program) is a).to.equal(true);
    expect(program.findCommand("b", program) is b).to.equal(true);
    expect(program.findCommand("c", program) is c).to.equal(true);
    expect(program.findCommand("missing", program) is null).to.equal(true);
    expect(a.findCommand("a", a) is a).to.equal(true);
    expect(a.findCommand("c", a) is c).to.equal(true);
    expect(a.findCommand("app", a) is null).to.equal(true);
    expect(a.findCommand("b", program) is b).to.equal(true);
}

@("Resolve sibling commands independently")
unittest {
    auto program = new Program("app");
    auto first = new Command("first");
    auto second = new Command("second");
    program.add(first);
    program.add(second);
    expect(program.findCommand("first") is first).to.equal(true);
    expect(program.findCommand("second") is second).to.equal(true);
}

@("Print an error to stderr")
unittest {
    auto command = new Command("c");
    expect(captureStderr({ command.error("something broke"); })).to.equal("error: something broke\n");
}

@("Print empty and successive error messages")
unittest {
    auto command = new Command("c");
    expect(captureStderr({ command.error(""); })).to.equal("error: \n");
    expect(captureStderr({ command.error("a"); command.error("b"); })).to.equal("error: a\nerror: b\n");
}

@("Require a program for orphan command usage and help")
unittest {
    auto orphan = new Command("orphan");
    expect({ orphan.usage(); }).to.throwException!AssertError;
    expect({ orphan.usage!true(); }).to.throwException!AssertError;
    expect({ orphan.printHelp(); }).to.throwException!AssertError;
}

@("Require a program for usage and help of an unattached subtree")
unittest {
    auto root = new Command("root");
    auto child = new Command("child");
    root.add(child);
    expect({ child.usage(); }).to.throwException!AssertError;
    expect({ root.usage(); }).to.throwException!AssertError;
    expect({ child.printHelp(); }).to.throwException!AssertError;
}

@("Run the program action with parsed options")
unittest {
    int seen = 0;
    Program program = new TestProgram("app")
        .option("-n, --number <n>", "Number")
        .action((args) {
            seen = 5;
            return 11;
        });
    expect(runArgs(program, "--number", "1")).to.equal(11);
    expect(seen).to.equal(5);
}

@("Run a subcommand action with parsed arguments")
unittest {
    string received;
    string commandName;
    auto sub = new TestCommand("echo")
        .argument("<text>", "Text")
        .action((args) {
            received = args.argument("text");
            commandName = args.command.name();
            return 3;
        });
    Program program = new TestProgram("app")
        .command(sub)
        .action((args) => 99);
    expect(runArgs(program, "echo", "hi")).to.equal(3);
    expect(received).to.equal("hi");
    expect(commandName).to.equal("echo");
    expect(runArgs(program)).to.equal(99);
}

@("Print program help when no action is selected")
unittest {
    Program program = new TestProgram("app");
    program.command(new TestCommand("sub"));
    auto expected = helpOf(program);
    int status = -1;
    auto output = captureStdout({ status = runArgs(program); });
    expect(status).to.equal(0);
    expect(output).to.equal(expected);
}

@("Print subcommand help when no action is selected")
unittest {
    auto sub = new TestCommand("sub").description("Sub command");
    Program program = new TestProgram("app");
    program.command(sub);
    auto expected = helpOf(sub);
    int status = -1;
    auto output = captureStdout({ status = runArgs(program, "sub"); });
    expect(status).to.equal(0);
    expect(output).to.equal(expected);
}

@("Run a program repeatedly with the same action")
unittest {
    Program program = new TestProgram("app").action((args) => 4);
    expect(runArgs(program)).to.equal(4);
    expect(runArgs(program)).to.equal(4);
}

@("Return the action's status based on parsed arguments")
unittest {
    Program program = new TestProgram("app")
        .argument("<value>", "Value")
        .action((args) => args.argument("value") == "ok" ? 0 : 1);
    expect(runArgs(program, "ok")).to.equal(0);
    expect(runArgs(program, "nope")).to.equal(1);
}

@("Report parse errors before running an action")
unittest {
    Program program = new TestProgram("app").argument("<value>", "Value");
    auto failure = collectCliExit({ runArgs(program); });
    expect(failure).to.not.beNull;
    expect(failure.status).to.equal(2);
    expect(failure.msg).to.equal("missing required argument 'value'");
}

@("Register option and argument completers on a command subtype")
unittest {
    auto command = new TestCommand("deploy")
        .option("-r, --registry <name>", "Registry", (prefix) => ["npm"])
        .option("-t, --tag [tag]", "Tag", "latest", (prefix) => ["latest", "next"])
        .argument("<package>", "Package", (prefix) => ["alpha"])
        .argument("[version]", "Version", "1.0", (prefix) => ["1.0", "2.0"]);
    expect(command.options.length).to.equal(2);
    expect(command.options[0].complete("")).to.equal(["npm"]);
    expect(command.options[1].defaultValue).to.equal("latest");
    expect(command.options[1].complete("")).to.equal(["latest", "next"]);
    expect(command.arguments.length).to.equal(2);
    expect(command.arguments[0].complete("")).to.equal(["alpha"]);
    expect(command.arguments[1].defaultValue).to.equal("1.0");
    expect(command.arguments[1].complete("")).to.equal(["1.0", "2.0"]);
}

@("Register option and argument completers on a program subtype")
unittest {
    Program program = new TestProgram("app")
        .option("-r, --registry <name>", "Registry", (prefix) => ["npm"])
        .option("-t, --tag [tag]", "Tag", "latest", (prefix) => ["next"])
        .argument("<package>", "Package", (prefix) => ["alpha"])
        .argument("[version]", "Version", "1.0", (prefix) => ["2.0"]);
    expect(program.options.length).to.equal(2);
    expect(program.options[0].complete("")).to.equal(["npm"]);
    expect(program.options[1].defaultValue).to.equal("latest");
    expect(program.arguments[0].complete("")).to.equal(["alpha"]);
    expect(program.arguments[1].defaultValue).to.equal("1.0");
}

@("Preserve builder subtype with variadic completion delegates")
unittest {
    auto command = new TestCommand("app").argument("[path...]", "Path", (prefix, previous) => [prefix]);
    auto program = new TestProgram("app").argument("[path...]", "Path", "default", (prefix, previous) => [prefix]);
    static assert(is(typeof(command) == TestCommand));
    static assert(is(typeof(program) == TestProgram));
    expect(command.arguments[0].hasVariadicCompleter()).to.equal(true);
    expect(program.arguments[0].hasVariadicCompleter()).to.equal(true);
    expect(program.arguments[0].defaultValue).to.equal("default");
}

@("Allow explicit null completion delegates")
unittest {
    auto command = new TestCommand("app").argument("[path...]", "Path", null, null);
    expect(command.arguments[0].hasCompleter()).to.equal(false);
    expect(command.arguments[0].defaultValue is null).to.equal(true);
    auto program = new TestProgram("app").argument("[path...]", "Path", null);
    expect(program.arguments[0].hasCompleter()).to.equal(false);
}

@("Preserve builder subtype with context-aware option delegates")
unittest {
    auto command = new TestCommand("app").option("-a, --add [item]", "Item", (prefix, previous) => [prefix]);
    auto program = new TestProgram("app").option("--add [item]", "Item", "default", (prefix, previous) => [prefix]);
    static assert(is(typeof(command) == TestCommand));
    static assert(is(typeof(program) == TestProgram));
    expect(command.options[0].hasContextCompleter()).to.equal(true);
    expect(program.options[0].hasContextCompleter()).to.equal(true);
    expect(program.options[0].defaultValue).to.equal("default");
}

@("Allow explicit null option completion delegates")
unittest {
    auto command = new TestCommand("app").option("--add [item]", "Item", null, null);
    expect(command.options[0].hasCompleter()).to.equal(false);
    auto program = new TestProgram("app").option("--add [item]", "Item", null);
    expect(program.options[0].hasCompleter()).to.equal(false);
}

@("Register negatable flags through formatted and object-based builders")
unittest {
    auto flag = Flag.fromString("--[no-]adopt", "Adopt");
    auto program = new TestProgram("app").flag(flag).option("--[no-]colour", "Colour");
    static assert(is(typeof(program) == TestProgram));
    expect(program.flags.length).to.equal(2);
    expect(program.flags[0] is flag).to.equal(true);
    expect(parseOk(program, "--no-adopt", "--colour").hasFlag("no-adopt")).to.equal(true);
    expect(parseOk(program, "--no-adopt", "--colour").hasFlag("colour")).to.equal(true);
}

@("Reject collisions with either form of a negatable flag in either registration order")
unittest {
    foreach (format; ["--adopt", "--no-adopt", "--adopt <value>", "--no-adopt [value]"]) {
        auto command = new Command("app").option("-a, --[no-]adopt", "Adopt");
        expect({ command.option(format, "Other"); }).to.throwException!AssertError;
        auto reversed = new Command("app").option(format, "Other");
        expect({ reversed.option("-a, --[no-]adopt", "Adopt"); }).to.throwException!AssertError;
    }
    auto command = new Command("app").option("--[no-]adopt", "Adopt");
    auto failure = collectException!AssertError(command.option("--no-adopt", "Other"));
    expect(failure !is null).to.equal(true);
    expect(failure.msg).to.equal("Option '--no-adopt' already exists");
    expect({ command.option("--[no-]no-adopt", "Other"); }).to.throwException!AssertError;
}

@("Reject negation syntax on value-taking options")
unittest {
    foreach (format; ["--[no-]adopt <value>", "--[no-]adopt [value]", "--[no-]adopt[value]", "--adopt--[no-]x"])
        expect({ new Command("app").option(format, "Adopt"); }).to.throwException!AssertError;
    expect({ Option.fromString("--[no-]adopt <value>", "Adopt"); }).to.throwException!AssertError;
    expect({ Option.fromString("--[no-]adopt [value]", "Adopt"); }).to.throwException!AssertError;
}
