module cmd.commands.help_test;

import std.array : join;
import std.exception : collectException;
import std.process : environment;

import fluent.asserts;

import cmd.ansi;
import cmd.command;
import cmd.commands.completion;
import cmd.commands.help;
import cmd.program;
import cmd.test_support;

@("Format usage for a bare program")
unittest {
    Program program = new TestProgram("app");
    expect(program.usage()).to.equal("app");
    expect(program.usage!true()).to.equal("app");
}

@("Format usage with positional arguments")
unittest {
    Program program = new TestProgram("app")
        .argument("<input>", "d")
        .argument("[output]", "d")
        .argument("[files...]", "d");
    expect(program.usage()).to.equal("app <input> [output] [files...]");
    expect(program.usage!true().stripAnsi()).to.equal("app <input> [output] [files...]");
}

@("Distinguish required and optional options in usage")
unittest {
    Program required = new TestProgram("app").option("-t, --target <n>", "d");
    expect(required.usage()).to.equal("app <options>");

    Program optional = new TestProgram("app").option("-p, --port [n]", "d");
    expect(optional.usage()).to.equal("app [options]");

    Program flags = new TestProgram("app").option("-v, --verbose", "d");
    expect(flags.usage()).to.equal("app [options]");

    Program mixed = new TestProgram("app").option("-v, --verbose", "d").option("-t, --target <n>", "d");
    expect(mixed.usage()).to.equal("app <options>");
}

@("Format nested usage with compile-time colour selection")
unittest {
    static string plainUsage(const Command command) @safe pure {
        return command.usage!false();
    }

    auto program = new TestProgram("app").helpOption("-h, --help", "d");
    auto group = new TestCommand("group");
    program.add(group);
    auto required = new TestCommand("required").option("--target <n>", "d").argument("<input>", "d");
    auto optional = new TestCommand("optional").option("--port [n]", "d");
    group.add(required);
    group.add(optional);

    immutable globalOptions = "[".brightBlack() ~ "global options".dim() ~ "]".brightBlack();
    immutable command = "<".brightBlack() ~ "command".dim() ~ ">".brightBlack() ~ " " ~ "...".brightBlack();
    immutable requiredOptions = "<".brightBlack() ~ "options".dim() ~ ">".brightBlack();
    immutable optionalOptions = "[".brightBlack() ~ "options".dim() ~ "]".brightBlack();
    immutable input = "<".brightBlack() ~ "input".dim() ~ ">".brightBlack();

    expect(plainUsage(program)).to.equal("app [options] <command> ...");
    expect(plainUsage(group)).to.equal("app [global options] group <command> ...");
    expect(plainUsage(required)).to.equal("app [global options] group required <options> <input>");
    expect(plainUsage(optional)).to.equal("app [global options] group optional [options]");
    expect(program.usage!true()).to.equal("app " ~ optionalOptions ~ " " ~ command);
    expect(group.usage!true()).to.equal("app " ~ globalOptions ~ " group " ~ command);
    expect(required.usage!true()).to.equal("app " ~ globalOptions ~ " group required " ~ requiredOptions ~ " " ~ input);
    expect(optional.usage!true()).to.equal("app " ~ globalOptions ~ " group optional " ~ optionalOptions);
}

@("Format usage containing options and arguments")
unittest {
    Program program = new TestProgram("app").option("-t, --target <n>", "d").argument("<input>", "d");
    expect(program.usage()).to.equal("app <options> <input>");
}

@("Include global flags in program usage")
unittest {
    Program help = new TestProgram("app").helpOption("-h, --help", "d");
    expect(help.usage()).to.equal("app [options]");

    Program versioned = new TestProgram("app").versionString("1").versionOption("--version", "d");
    expect(versioned.usage()).to.equal("app [options]");

    Program both = new TestProgram("app")
        .versionString("1")
        .versionOption("--version", "d")
        .helpOption("-h, --help", "d");
    expect(both.usage()).to.equal("app [options]");
}

@("Combine global flags and local options in usage")
unittest {
    Program required = new TestProgram("app").helpOption("-h, --help", "d").option("-t, --target <n>", "d");
    expect(required.usage()).to.equal("app <options>");

    Program optional = new TestProgram("app").helpOption("-h, --help", "d").option("-p, --port [n]", "d");
    expect(optional.usage()).to.equal("app [options]");

    Program withArgument = new TestProgram("app").helpOption("-h, --help", "d").argument("<input>", "d");
    expect(withArgument.usage()).to.equal("app [options] <input>");
}

@("Include the command placeholder in program usage")
unittest {
    Program program = new TestProgram("app").helpOption("-h, --help", "d");
    program.command(new TestCommand("sub"));
    expect(program.usage()).to.equal("app [options] <command> ...");
}

@("Include global and local options in subcommand usage")
unittest {
    Program program = new TestProgram("app").helpOption("-h, --help", "d");
    auto sub = new TestCommand("sub");
    program.add(sub);
    sub.option("-v, --verbose", "d");
    expect(sub.usage()).to.equal("app [global options] sub [options]");
}

@("Format usage for a bare subcommand")
unittest {
    Program program = new TestProgram("app");
    auto sub = new TestCommand("sub");
    program.add(sub);
    expect(sub.usage()).to.equal("app sub");
    expect(sub.usage!true()).to.equal("app sub");
}

@("Include global options without local options in usage")
unittest {
    Program program = new TestProgram("app").helpOption("-h, --help", "d");
    auto sub = new TestCommand("sub");
    program.add(sub);
    expect(sub.usage()).to.equal("app [global options] sub");

    Program versioned = new TestProgram("app").versionString("1").versionOption("--version", "d");
    auto other = new TestCommand("other");
    versioned.add(other);
    expect(other.usage()).to.equal("app [global options] other");
}

@("Format subcommand usage with optional options and arguments")
unittest {
    Program program = new TestProgram("app");
    auto sub = new TestCommand("sub");
    program.add(sub);
    sub.option("-v, --verbose", "d");
    sub.argument("<name>", "d");
    expect(sub.usage()).to.equal("app sub [options] <name>");
}

@("Format subcommand usage with required options")
unittest {
    Program program = new TestProgram("app");
    auto sub = new TestCommand("sub");
    program.add(sub);
    sub.option("-t, --target <n>", "d");
    expect(sub.usage()).to.equal("app sub <options>");
}

@("Format usage for nested commands with global options")
unittest {
    Program program = new TestProgram("app").helpOption("-h, --help", "d");
    auto remote = new TestCommand("remote");
    program.add(remote);
    auto add = new TestCommand("add");
    remote.add(add);
    add.argument("<url>", "d");
    expect(remote.usage()).to.equal("app [global options] remote <command> ...");
    expect(add.usage()).to.equal("app [global options] remote add <url>");
}

@("Include the full command chain in deep usage")
unittest {
    Program program = new TestProgram("app");
    auto remote = new TestCommand("remote");
    program.add(remote);
    auto add = new TestCommand("add");
    remote.add(add);
    auto deep = new TestCommand("deep");
    add.add(deep);
    expect(deep.usage()).to.equal("app remote add deep");
    expect(deep.chain.length).to.equal(4);
}

@("Print help and return success")
unittest {
    Program program = new TestProgram("app");
    int status = -1;
    auto output = captureStdout({ status = program.printHelp(); });
    expect(status).to.equal(0);
    expect(output.stripAnsi()).to.equal("Usage:\n  app\n");
}

@("Print styled usage for a bare program")
unittest {
    auto output = helpOf(new TestProgram("app"));
    expect(output).to.equal(bold("Usage:") ~ "\n  app\n");
}

@("Include the program description in help")
unittest {
    Program program = new TestProgram("app").description("Does things");
    expect(helpOf(program).stripAnsi()).to.equal("Usage:\n  app\n\nDescription:\n  Does things\n");
}

@("Style help section headings")
unittest {
    Program program = new TestProgram("app").description("Does things");
    auto output = helpOf(program);
    expect(output).to.contain(bold("Usage:"));
    expect(output).to.contain(bold("Description:"));
}

@("List required and variadic arguments in help")
unittest {
    Program program = new TestProgram("app")
        .argument("<input>", "Input file")
        .argument("[files...]", "More files");
    auto expected = [
        "Usage:",
        "  app <input> [files...]",
        "",
        "Arguments:",
        "  input  Input file",
        "  files  More files",
    ].join("\n") ~ "\n";
    expect(helpOf(program).stripAnsi()).to.equal(expected);
}

@("List flags and options with defaults in help")
unittest {
    Program program = new TestProgram("app")
        .option("-q, --quiet", "Quiet")
        .option("-o, --output [file]", "Output file", "a.out");
    auto expected = [
        "Usage:",
        "  app [options]",
        "",
        "Options:",
        "  -o, --output [file]" ~ sp(2) ~ "Output file",
        "  -q, --quiet" ~ sp(10) ~ "Quiet",
    ].join("\n") ~ "\n";
    expect(helpOf(program).stripAnsi()).to.equal(expected);
}

@("Include subcommand arguments and options in help")
unittest {
    auto program = new TestProgram("app");
    auto greet = new TestCommand("greet");
    program.add(greet);
    greet.description("Greet someone")
        .argument("<name>", "Name of person")
        .option("--excited", "Add excitement")
        .option("-t, --times <n>", "Repeat count");

    expect(greet.usage()).to.equal("app greet <options> <name>");

    auto expected = [
        "Usage:",
        "  app greet <options> <name>",
        "",
        "Description:",
        "  Greet someone",
        "",
        "Arguments:",
        "  name" ~ sp(13) ~ "Name of person",
        "",
        "Options:",
        "  " ~ sp(4) ~ "--excited" ~ sp(4) ~ "Add excitement",
        "  -t, --times <n>" ~ sp(2) ~ "Repeat count",
    ].join("\n") ~ "\n";
    auto output = helpOf(greet);
    expect(output.stripAnsi()).to.equal(expected);
    expect(output).to.startWith(bold("Usage:") ~ "\n");
    expect(output).to.contain(bold("Arguments:"));
    expect(output).to.contain(bold("Options:"));
}

@("Print program help with global flags and commands")
unittest {
    Program program = new TestProgram("app")
        .description("My app")
        .versionString("1.0.0")
        .versionOption("--version", "Show version")
        .helpOption("-h, --help", "Show help");
    program.command(new TestCommand("deploy").description("Deploy"));
    program.command(new TestCommand("alpha"));
    program.command(new TestCommand("build").description("Build it"));

    auto expected = [
        "Usage:",
        "  app [options] <command> ...",
        "",
        "Description:",
        "  My app",
        "",
        "Commands:",
        "  alpha" ~ sp(10),
        "  build" ~ sp(10) ~ "Build it",
        "  deploy" ~ sp(9) ~ "Deploy",
        "",
        "Options:",
        "  -h, --help" ~ sp(5) ~ "Show help",
        "  " ~ sp(4) ~ "--version" ~ sp(2) ~ "Show version",
    ].join("\n") ~ "\n";
    expect(helpOf(program).stripAnsi()).to.equal(expected);
}

@("List the built-in help command")
unittest {
    Program program = new TestProgram("app");
    program.command(new TestHelpCommand());
    auto expected = [
        "Usage:",
        "  app <command> ...",
        "",
        "Commands:",
        "  help  Show help for command",
    ].join("\n") ~ "\n";
    expect(helpOf(program).stripAnsi()).to.equal(expected);
}

@("List the custom help command description")
unittest {
    Program program = new TestProgram("app");
    program.command(new TestHelpCommand("Display help"));
    expect(helpOf(program).stripAnsi()).to.contain("  help  Display help\n");
}

@("Construct a help command in safe pure nothrow code")
unittest {
    static HelpCommand createCommand(string description) @safe pure nothrow {
        return new HelpCommand(description);
    }

    expect(createCommand("Custom").description()).to.equal("Custom");
}

@("Set the default and custom help command descriptions")
unittest {
    auto help = new HelpCommand();
    expect(help.name()).to.equal("help");
    expect(help.description()).to.equal("Show help for command");
    expect(new HelpCommand("Custom").description()).to.equal("Custom");
}

@("Format usage for the help command")
unittest {
    Program program = new TestProgram("app");
    auto help = new TestHelpCommand();
    program.command(help);
    expect(help.usage()).to.equal("app help [command...]");
}

@("Complete top-level command names through the help command")
unittest {
    auto help = new HelpCommand();
    auto program = new TestProgram("app")
        .command(help)
        .command(new TestCommand("build"))
        .command(new TestCommand("remote"));
    auto argument = help.arguments[0];
    expect(argument.hasVariadicCompleter()).to.equal(true);
    expect(argument.complete("")).to.equal(["help", "build", "remote"]);
    expect(argument.complete("re")).to.equal(["remote"]);
    expect(argument.complete("unknown").length).to.equal(0);
}

@("Complete immediate children of the entered help command path")
unittest {
    auto help = new HelpCommand();
    auto program = new TestProgram("app")
        .command(help)
        .command(new TestCommand("remote")
            .command(new TestCommand("add")
                .command(new TestCommand("ssh"))
                .command(new TestCommand("https")))
            .command(new TestCommand("remove")))
        .command(new TestCommand("build"));
    auto argument = help.arguments[0];
    expect(argument.complete("", ["remote"])).to.equal(["add", "remove"]);
    expect(argument.complete("a", ["remote"])).to.equal(["add"]);
    expect(argument.complete("", ["remote", "add"])).to.equal(["ssh", "https"]);
    expect(argument.complete("h", ["remote", "add"])).to.equal(["https"]);
    expect(argument.complete("", ["build"]).length).to.equal(0);
    expect(argument.complete("", ["missing"]).length).to.equal(0);
    expect(argument.complete("", ["remote", "missing"]).length).to.equal(0);
    expect(argument.complete("", ["add"]).length).to.equal(0);
}

@("Complete no help command names without an attached program")
unittest {
    auto help = new HelpCommand();
    expect(help.arguments[0].complete("").length).to.equal(0);
    auto group = new TestCommand("group").command(help);
    expect(help.arguments[0].complete("").length).to.equal(0);
}

@("Complete nested help command paths through completion suggest")
unittest {
    auto program = new TestProgram("app")
        .command(new HelpCommand())
        .command(new CompletionCommand())
        .command(new TestCommand("remote")
            .command(new TestCommand("add"))
            .command(new TestCommand("remove")));
    expect(captureStdout({ runArgs(program, "completion", "suggest", "--", "help:0", "re"); }))
        .to.equal("remote\n");
    expect(captureStdout({ runArgs(program, "completion", "suggest", "--", "help:0", "", "remote"); }))
        .to.equal("add\nremove\n");
    expect(captureStdout({ runArgs(program, "completion", "suggest", "--", "help:0", "a", "remote"); }))
        .to.equal("add\n");
    expect(captureStdout({ runArgs(program, "completion", "suggest", "--", "help:0", "", "missing"); }))
        .to.equal("");
}

@("Print program help through the help command")
unittest {
    Program program = new TestProgram("app").description("App");
    auto build = new TestCommand("build").description("Build it");
    program.command(build).command(new TestHelpCommand());
    auto expected = helpOf(program);

    int status = -1;
    auto output = captureStdout({ status = runArgs(program, "help"); });
    expect(status).to.equal(0);
    expect(output).to.equal(expected);
}

@("Print subcommand help through the help command")
unittest {
    Program program = new TestProgram("app").description("App");
    auto build = new TestCommand("build")
        .description("Build it")
        .argument("<target>", "Target");
    program.command(build).command(new TestHelpCommand());
    auto expected = helpOf(build);

    int status = -1;
    auto output = captureStdout({ status = runArgs(program, "help", "build"); });
    expect(status).to.equal(0);
    expect(output).to.equal(expected);
    expect(output).to.not.equal(helpOf(program));
}

@("Print nested command help through the help command")
unittest {
    Program program = new TestProgram("app");
    auto remote = new TestCommand("remote").description("Remote");
    program.command(remote).command(new TestHelpCommand());
    auto add = new TestCommand("add").description("Add remote").argument("<url>", "Url");
    remote.add(add);
    auto expected = helpOf(add);

    int status = -1;
    auto output = captureStdout({ status = runArgs(program, "help", "remote", "add"); });
    expect(status).to.equal(0);
    expect(output).to.equal(expected);
}

@("Reject an unknown command passed to help")
unittest {
    Program program = new TestProgram("app");
    program.command(new TestHelpCommand());
    auto failure = collectCliExit({ runArgs(program, "help", "nope"); });
    expect(failure).to.not.beNull;
    expect(failure.status).to.equal(2);
    expect(failure.msg).to.equal("unknown command: nope");
}

@("Reject an unknown nested command passed to help")
unittest {
    Program program = new TestProgram("app");
    auto build = new TestCommand("build");
    program.command(build).command(new TestHelpCommand());
    auto failure = collectCliExit({ runArgs(program, "help", "build", "nope"); });
    expect(failure).to.not.beNull;
    expect(failure.status).to.equal(2);
    expect(failure.msg).to.equal("unknown command: nope");
}

@("Reject the help command when it is not registered")
unittest {
    Program program = new TestProgram("app");
    program.command(new TestCommand("build"));
    auto failure = collectCliExit({ runArgs(program, "help", "nope"); });
    expect(failure).to.not.beNull;
    expect(failure.msg).to.equal("unknown command 'help'");
}

@("Include choice labels and defaults in help")
unittest {
    Program program = new TestProgram("app")
        .option("-f, --format [fmt:json|yaml]", "Output format", "json")
        .argument("<n:int>", "Count");
    auto expected = [
        "Usage:",
        "  app [options] <n>",
        "",
        "Arguments:",
        "  n" ~ sp(25) ~ "Count",
        "",
        "Options:",
        "  -f, --format [json|yaml]" ~ sp(2) ~ "Output format",
    ].join("\n") ~ "\n";
    expect(helpOf(program).stripAnsi()).to.equal(expected);
}

@("Use choices instead of parameter names in usage")
unittest {
    Program program = new TestProgram("app").argument("<format:json|yaml>", "d");
    expect(program.usage()).to.equal("app <json|yaml>");
}

@("Respect NO_COLOR in help formatting")
unittest {
    Program program = new TestProgram("app")
        .argument("<input>", "Input")
        .option("-f, --format <format:a|b>", "Format");
    environment["NO_COLOR"] = "1";
    scope (exit)
        environment.remove("NO_COLOR");
    const output = helpOf(program);
    expect(output).to.not.contain("\x1B[90m");
    expect(output).to.contain("\x1B[1mUsage:\x1B[0m");
}

@("Align negatable and ordinary flags in help")
unittest {
    auto program = new TestProgram("app")
        .option("-a, --[no-]adopt", "Adopt existing resources")
        .option("--[no-]color", "Enable coloured output")
        .helpOption("-h, --help", "Show help")
        .option("-v, --verbose", "Increase verbosity");
    const marker = "[".brightBlack() ~ "no-".dim() ~ "]".brightBlack();
    const expected = [
        "Usage:".bold(),
        "  app " ~ "[".brightBlack() ~ "options".dim() ~ "]".brightBlack(),
        "",
        "Options:".bold(),
        "  -a, --" ~ marker ~ "adopt" ~ sp(2) ~ "Adopt existing resources",
        "      --" ~ marker ~ "color" ~ sp(2) ~ "Enable coloured output",
        "  -h, --help" ~ sp(8) ~ "Show help",
        "  -v, --verbose" ~ sp(5) ~ "Increase verbosity",
    ].join("\n") ~ "\n";
    expect(helpOf(program)).to.equal(expected);
}

@("Use dim negation markers when NO_COLOR is set")
unittest {
    auto program = new TestProgram("app").option("--[no-]color", "Enable coloured output");
    environment["NO_COLOR"] = "1";
    scope (exit)
        environment.remove("NO_COLOR");
    const output = helpOf(program);
    expect(output).to.not.contain("\x1B[90m");
    expect(output).to.contain("--" ~ "[".dim() ~ "no-".dim() ~ "]".dim() ~ "color");
}
