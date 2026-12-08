module cmd.completions.fish_test;

import std.algorithm : count;

import fluent.asserts;

import cmd.argument;
import cmd.completions.fish;
import cmd.option;
import cmd.program;
import cmd.test_support;

@("Generate and register a complete Fish script")
unittest {
    auto script = FishCompletion.generate(completionProgram());
    expect(script).to.startWith("# fish completion for my-app\n");
    expect(script).to.contain("complete -c 'my-app' -f -a '(__my_app)'");
    foreach (placeholder; ["@PROGRAM@", "@FN@", "@NAME@", "@LOAD@", "@OPTION@", "@ARGUMENT@", "@VERSION@"])
        expect(script).to.not.contain(placeholder);
}

@("Sanitise program names for Fish functions")
unittest {
    auto script = FishCompletion.generate(new TestProgram("my.app-2").command(new TestCommand("go")));
    expect(script).to.contain("function __my_app_2_load");
    expect(script).to.contain("complete -c 'my.app-2' -f -a '(__my_app_2)'");
}

@("Generate completion data for the command hierarchy")
unittest {
    auto script = FishCompletion.generate(completionProgram());
    expect(script).to.contain("case ''\n            printf '%s\\t%s\\t%s\\n' s 'serve'");
    expect(script).to.contain(`printf '%s\t%s\t%s\n' s 'serve' 'Serve files, it\'s \'quoted\''`);
    expect(script).to.contain(`printf '%s\t%s\t%s\n' s 'remote' 'Manage remotes'`);
    expect(script).to.contain(`printf '%s\t%s\t%s\n' s 'rm' ''`);
    expect(script).to.contain("case 'remote add'\n");
    expect(script).to.contain("case 'remote rm'\n");
}

@("Include global help and version flags")
unittest {
    auto script = FishCompletion.generate(completionProgram());
    expect(script.count(`printf '%s\t%s\t%s\n' f '--help' 'Show help'`)).to.equal(5);
    expect(script.count(`printf '%s\t%s\t%s\n' f '-h' 'Show help'`)).to.equal(5);
    expect(script.count(`printf '%s\t%s\t%s\n' f '--version' 'Show version'`)).to.equal(5);
}

@("Generate local flag and option entries")
unittest {
    auto script = FishCompletion.generate(completionProgram());
    expect(script).to.contain(`printf '%s\t%s\t%s\n' f '-v' 'Verbose'`);
    expect(script).to.contain(`printf '%s\t%s\t%s\n' f '--verbose' 'Verbose'`);
    expect(script).to.contain(`printf '%s\t%s\t%s\n' o '-p' 'Port'`);
    expect(script).to.contain(`printf '%s\t%s\t%s\n' o '--port' 'Port'`);
    expect(script).to.contain(`printf '%s\t%s\t%s\n' o '--format' 'Output format'`);
}

@("Omit unconfigured global flags")
unittest {
    auto script = FishCompletion.generate(new TestProgram("app").option("-x, --xx", "d").command(new TestCommand("go")));
    expect(script).to.not.contain("f '--help'");
    expect(script).to.not.contain("f '--version'");
}

@("Generate typed option completion rules")
unittest {
    auto script = FishCompletion.generate(completionProgram());
    expect(script).to.contain("case 'serve:--format'\n            printf '%s\\n' words 'json' 'yaml'\n");
    expect(script).to.contain("case 'serve:--config'\n            echo file\n");
    expect(script).to.contain("case 'serve:--root'\n            echo dir\n");
    expect(script).to.not.contain("'serve:--port'");
    expect(script).to.not.contain("'serve:-p'");
    expect(script).to.not.contain("'serve:--name'");
}

@("Complete file options through either alias")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("go")
        .option("-f, --file [path:file]", "File"));
    expect(FishCompletion.generate(program)).to.contain("case 'go:-f' 'go:--file'\n            echo file\n");
}

@("Generate positional argument completion rules")
unittest {
    auto script = FishCompletion.generate(completionProgram());
    expect(script).to.contain(
        "case 'serve'\n            switch $argv[2]\n                case 0\n                    echo dir\n"
        ~ "                case '*'\n");
    expect(script).to.contain(
        "case 'remote rm'\n            switch $argv[2]\n                case 0\n"
        ~ "                    printf '%s\\n' words 'a' 'b'\n");
    expect(script).to.not.contain("case 'remote add'\n            switch");
}

@("Complete variadic file arguments")
unittest {
    auto program = new TestProgram("app").argument("<files:file...>", "Files");
    expect(FishCompletion.generate(program)).to.contain(
        "case ''\n            switch $argv[2]\n                case '*'\n                    echo file\n");
}

@("Quote choices containing spaces")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("go").argument("<kind:a b|c>", "Kind"));
    expect(FishCompletion.generate(program)).to.contain("printf '%s\\n' words 'a b' 'c'");
}

@("Escape backslashes in descriptions")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("go").description("back\\slash"));
    expect(FishCompletion.generate(program)).to.contain(`s 'go' 'back\\slash'`);
}

@("Generate dynamic option and argument completers")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("install")
        .add(Option.fromString("-r, --registry <name>", "Registry").completer((prefix) => ["npm"]))
        .add(Option.fromString("-f, --format <format:a|b>", "Format").completer((prefix) => ["c"]))
        .add(Argument.fromString("<package>", "Package").completer((prefix) => ["alpha"])));
    auto script = FishCompletion.generate(program);
    expect(script).to.contain("case 'install:-r' 'install:--registry'\n            printf '%s\\n' dynamic 'install:--registry'\n");
    expect(script).to.contain("case 'install:-f' 'install:--format'\n            printf '%s\\n' dynamic 'install:--format'\n");
    expect(script).to.contain("case 0\n                    printf '%s\\n' dynamic 'install:0'\n");
    expect(script).to.contain("case dynamic\n            for v in ('app' completion suggest -- $spec[2] \"$prefix\" 2>/dev/null)\n");
    expect(script).to.not.contain("words 'a' 'b'");
}

@("Omit dynamic completion without custom completers")
unittest {
    expect(FishCompletion.generate(completionProgram())).to.not.contain("dynamic '");
}

@("Generate completion history for a variadic argument")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("paths")
        .option("-r, --registry <name>", "Registry")
        .option("-v, --verbose", "Verbose")
        .argument("<root>", "Root")
        .argument("[path...]", "Path", (prefix, previous) => [prefix]));
    const script = FishCompletion.generate(program);
    expect(script).to.contain("case '*'\n                    printf '%s\\n' variadic 'paths:1' 2\n");
    expect(script).to.contain(`if test "$w" != -; and string match -q -- '-*' $w`);
    expect(script).to.contain(`else if test $ended -eq 0; and string match -q -- '-*' $cur`);
    expect(script).to.contain("set previous $positionals[$start..-1]");
    expect(script).to.contain(`completion suggest -- $spec[2] "$prefix" $previous`);
}

@("Generate completion history for repeated options and aliases")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("install")
        .option("-a, --add [item]", "Item", (prefix, previous) => [prefix])
        .option("--other [item]", "Other"));
    const script = FishCompletion.generate(program);
    expect(script).to.contain("case 'install:-a' 'install:--add'\n            printf '%s\\n' repeated 'install:--add' '-a' '--add'");
    expect(script).to.contain(`contains -- "$option_names[$i]" $spec[3..-1]`);
    expect(script).to.contain(`completion suggest -- $spec[2] "$prefix" $previous`);
}

@("Generate both forms of negatable flags for Fish")
unittest {
    auto program = new TestProgram("app").option("-a, --[no-]adopt", "Adopt");
    const script = FishCompletion.generate(program);
    foreach (name; ["-a", "--adopt", "--no-adopt"])
        expect(script).to.contain(" f '" ~ name ~ "' 'Adopt'");
    expect(script).to.not.contain("--[no-]adopt");
}
