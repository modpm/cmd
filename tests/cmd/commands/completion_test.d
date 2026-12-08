module cmd.commands.completion_test;

import std.algorithm : canFind;
import std.array : join;
import std.process : environment;

import fluent.asserts;

import cmd.argument;
import cmd.commands.completion;
import cmd.option;
import cmd.program;
import cmd.test_support;

class TestCompletionCommand : CompletionCommand {
    mixin ThrowOnError;
}

Program completionHost() {
    return new TestProgram("app")
        .command(new TestCommand("install")
            .add(Option.fromString("-r, --registry <name>", "Registry").completer((prefix) => ["npm", "github"]))
            .add(Option.fromString("--tag <tag>", "Tag"))
            .option("--echo <value>", "Echo", (prefix) => [prefix ~ "!"])
            .option("-a, --add [item]", "Item", "default", (prefix, previous) {
                string[] values = ["prefix:" ~ prefix];
                foreach (value; previous)
                    values ~= "previous:" ~ value;
                return values;
            })
            .argument("<package>", "Package", (prefix) => ["alpha", "beta"])
            .add(Argument.fromString("[extra]", "Extra")))
        .command(new TestCommand("remote")
            .command(new TestCommand("rm").add(Argument.fromString("<name>", "Name").completer((prefix) => ["origin"]))))
        .command(new TestCommand("broken")
            .add(Argument.fromString("<name>", "Name").completer(delegate string[](string prefix) { throw new Exception("boom"); })))
        .command(new TestCommand("paths")
            .argument("<root>", "Root")
            .argument("[path...]", "Path", (prefix, previous) {
                string[] values = ["prefix:" ~ prefix];
                foreach (value; previous)
                    values ~= "previous:" ~ value;
                return values;
            }))
        .command(new TestCompletionCommand());
}

string[] shellNames() {
    return new CompletionCommand().subcommands[0].arguments[0].valueType.choices.dup;
}

string completionOutput(string[] args...) {
    auto program = completionHost();
    return captureStdout({ runArgs(program, args); });
}

void withShell(string value, scope void delegate() action) {
    const previous = environment.get("SHELL");
    scope (exit) {
        if (previous is null)
            environment.remove("SHELL");
        else
            environment["SHELL"] = previous;
    }
    if (value is null)
        environment.remove("SHELL");
    else
        environment["SHELL"] = value;
    action();
}

@("Construct a completion command in safe pure nothrow code")
unittest {
    static CompletionCommand createCommand(string description) @safe pure nothrow {
        return new CompletionCommand(description);
    }

    expect(createCommand("Custom").description()).to.equal("Custom");
}

@("Set the default and custom completion descriptions")
unittest {
    auto command = new CompletionCommand();
    expect(command.name()).to.equal("completion");
    expect(command.description()).to.equal("Shell completion");
    expect(new CompletionCommand("Custom").description()).to.equal("Custom");
}

@("Register generate and suggest subcommands")
unittest {
    auto command = new CompletionCommand();
    expect(command.subcommands.length).to.equal(2);
    expect(command.subcommands[0].name()).to.equal("generate");
    expect(command.subcommands[1].name()).to.equal("suggest");
}

@("Define the supported shell argument for generate")
unittest {
    auto generate = new CompletionCommand().subcommands[0];
    expect(generate.arguments.length).to.equal(1);
    expect(generate.arguments[0].name).to.equal("shell");
    expect(generate.arguments[0].required).to.equal(false);
    expect(shellNames().length > 0).to.equal(true);
}

@("Define the parameter, prefix and previous arguments for suggest")
unittest {
    auto suggest = new CompletionCommand().subcommands[1];
    expect(suggest.arguments.length).to.equal(3);
    expect(suggest.arguments[0].name).to.equal("parameter");
    expect(suggest.arguments[0].required).to.equal(true);
    expect(suggest.arguments[1].name).to.equal("prefix");
    expect(suggest.arguments[1].required).to.equal(false);
    expect(suggest.arguments[2].name).to.equal("previous");
    expect(suggest.arguments[2].required).to.equal(false);
    expect(suggest.arguments[2].variadic).to.equal(true);
}

@("Generate distinct scripts for all supported shells")
unittest {
    bool[string] seen;
    foreach (shell; shellNames()) {
        auto script = completionOutput("completion", "generate", shell);
        expect(script.length > 0).to.equal(true).because(shell);
        expect(script.canFind("app")).to.equal(true).because(shell);
        expect((script in seen) is null).to.equal(true).because(shell);
        seen[script] = true;
    }
}

@("Detect the login shell when none is specified")
unittest {
    foreach (shell; shellNames())
        withShell("/usr/bin/" ~ shell, {
            expect(completionOutput("completion", "generate")).to.equal(completionOutput("completion", "generate", shell))
                .because(shell);
        });
}

@("Prefer an explicitly specified shell")
unittest {
    const shells = shellNames();
    withShell("/usr/bin/" ~ shells[0], {
        expect(completionOutput("completion", "generate", shells[$ - 1]))
            .to.not.equal(completionOutput("completion", "generate"));
    });
}

@("Reject missing or unsupported login shells")
unittest {
    const message = "cannot detect the login shell, specify one of: " ~ shellNames().join(", ");
    foreach (value; [null, "", "/bin/tcsh"]) {
        withShell(value, {
            auto program = completionHost();
            auto failure = collectCliExit({ runArgs(program, "completion", "generate"); });
            expect(failure).to.not.beNull;
            expect(failure.status).to.equal(2);
            expect(failure.msg).to.equal(message);
        });
    }
}

@("Resolve dynamic completion targets and aliases")
unittest {
    expect(completionOutput("completion", "suggest", "install:--registry")).to.equal("npm\ngithub\n");
    expect(completionOutput("completion", "suggest", "install:-r")).to.equal("npm\ngithub\n");
    expect(completionOutput("completion", "suggest", "install:0")).to.equal("alpha\nbeta\n");
    expect(completionOutput("completion", "suggest", "remote rm:0")).to.equal("origin\n");
}

@("Forward prefixes to dynamic completers")
unittest {
    expect(completionOutput("completion", "suggest", "install:--echo")).to.equal("!\n");
    expect(completionOutput("completion", "suggest", "--", "install:--echo", "hel")).to.equal("hel!\n");
    expect(completionOutput("completion", "suggest", "--", "install:--echo", "")).to.equal("!\n");
    expect(completionOutput("completion", "suggest", "--", "install:--echo", "-x")).to.equal("-x!\n");
}

@("Return no suggestions for an empty completer result")
unittest {
    expect(completionOutput("completion", "suggest", "broken:0")).to.equal("");
}

@("Reject parameters without a matching dynamic completer")
unittest {
    foreach (parameter; ["install:--tag", "install:-t", "install:1", "install:2", "install:name", "install:-1"]) {
        auto program = completionHost();
        auto failure = collectCliExit({ runArgs(program, "completion", "suggest", parameter); });
        expect(failure).to.not.beNull.because(parameter);
        expect(failure.status).to.equal(2);
        expect(failure.msg).to.equal("no suggestions for parameter '" ~ parameter ~ "'");
    }
}

@("Reject unknown command paths in completion parameters")
unittest {
    auto program = completionHost();
    auto failure = collectCliExit({ runArgs(program, "completion", "suggest", "nosuch:0"); });
    expect(failure).to.not.beNull;
    expect(failure.status).to.equal(2);
    expect(failure.msg).to.equal("unknown command 'nosuch' in parameter 'nosuch:0'");
}

@("Reject malformed completion parameters")
unittest {
    auto program = completionHost();
    auto failure = collectCliExit({ runArgs(program, "completion", "suggest", "invalid"); });
    expect(failure).to.not.beNull;
    expect(failure.status).to.equal(2);
    expect(failure.msg).to.equal("invalid parameter 'invalid': expected command path and name separated by ':'");
}

@("Forward ordered previous values to a variadic argument completer")
unittest {
    expect(completionOutput("completion", "suggest", "paths:1")).to.equal("prefix:\n");
    expect(completionOutput("completion", "suggest", "paths:1", "re")).to.equal("prefix:re\n");
    expect(completionOutput("completion", "suggest", "--", "paths:1", "", "one", "two words", "", "-x", "a=b"))
        .to.equal("prefix:\nprevious:one\nprevious:two words\nprevious:\nprevious:-x\nprevious:a=b\n");
}

@("Reject previous values for non-variadic arguments")
unittest {
    auto program = completionHost();
    auto failure = collectCliExit({ runArgs(program, "completion", "suggest", "--", "install:0", "", "extra"); });
    expect(failure).to.not.beNull;
    expect(failure.status).to.equal(2);
    expect(failure.msg).to.equal("previous values require a variadic argument or an option");
}

@("Forward ordered previous values to either option alias")
unittest {
    foreach (parameter; ["install:--add", "install:-a"]) {
        expect(completionOutput("completion", "suggest", parameter)).to.equal("prefix:\n");
        expect(completionOutput("completion", "suggest", parameter, "b")).to.equal("prefix:b\n");
        expect(completionOutput("completion", "suggest", "--", parameter, "b", "foo", "two words", "", "-x", "a=b"))
            .to.equal("prefix:b\nprevious:foo\nprevious:two words\nprevious:\nprevious:-x\nprevious:a=b\n");
    }
}

@("Ignore option history for a prefix-only completer")
unittest {
    expect(completionOutput("completion", "suggest", "--", "install:--echo", "b", "foo"))
        .to.equal("b!\n");
}
