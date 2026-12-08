module cmd.completions.nu_test;

import std.algorithm : count;

import fluent.asserts;

import cmd.argument;
import cmd.completions.nu;
import cmd.option;
import cmd.program;
import cmd.test_support;

@("Generate and import a Nushell completion module")
unittest {
    auto script = NuCompletion.generate(completionProgram());
    expect(script).to.startWith("# nushell completion for my-app\n");
    expect(script).to.contain("module completions-my_app {\n");
    expect(script).to.contain("}\n\nuse completions-my_app *\n");
}

@("Export external declarations for the command hierarchy")
unittest {
    auto script = NuCompletion.generate(completionProgram());
    expect(script).to.contain("export extern \"my-app\" [\n");
    expect(script).to.contain("export extern \"my-app serve\" [\n");
    expect(script).to.contain("export extern \"my-app remote\" [\n");
    expect(script).to.contain("export extern \"my-app remote add\" [\n");
    expect(script).to.contain("export extern \"my-app remote rm\" [\n");
}

@("Include command descriptions as comments")
unittest {
    auto script = NuCompletion.generate(completionProgram());
    expect(script).to.contain("    # Serve files, it's 'quoted'\n    export extern \"my-app serve\" [\n");
    expect(script).to.contain("    # Manage remotes\n    export extern \"my-app remote\" [\n");
    expect(script).to.not.contain("# \n");
}

@("Include global and local flags in declarations")
unittest {
    auto script = NuCompletion.generate(completionProgram());
    expect(script.count("        --help(-h) # Show help\n")).to.equal(5);
    expect(script.count("        --version # Show version\n")).to.equal(5);
    expect(script).to.contain("        --quiet(-q) # Quiet\n");
    expect(script).to.contain("        --verbose(-v) # Verbose\n");
}

@("Map option value types to Nushell types")
unittest {
    auto script = NuCompletion.generate(completionProgram());
    expect(script).to.contain("        --port(-p): int # Port\n");
    expect(script).to.contain("        --format: string@\"nu-complete my-app serve format\" # Output format\n");
    expect(script).to.contain("        --config: path # Config file\n");
    expect(script).to.contain("        --root: directory # Root\n");
    expect(script).to.contain("        --name: string # Name\n");
}

@("Map positional argument value types to Nushell types")
unittest {
    auto script = NuCompletion.generate(completionProgram());
    expect(script).to.contain("        root: directory # Document root\n");
    expect(script).to.contain("        ...ids: int # Ids\n");
    expect(script).to.contain("        name: string # Remote name\n");
    expect(script).to.contain("        name: string@\"nu-complete my-app remote rm name\" # Remote name\n");
}

@("Generate completers for choice values")
unittest {
    auto script = NuCompletion.generate(completionProgram());
    expect(script).to.contain("    def \"nu-complete my-app serve format\" [] {\n        [\"json\" \"yaml\"]\n    }\n");
    expect(script).to.contain("    def \"nu-complete my-app remote rm name\" [] {\n        [\"a\" \"b\"]\n    }\n");
}

@("Complete optional choice arguments")
unittest {
    auto program = new TestProgram("app").argument("[shell:a|b]", "Shell");
    expect(NuCompletion.generate(program)).to.contain("        shell?: string@\"nu-complete app shell\" # Shell\n");
}

@("Sanitise hyphens in positional argument names")
unittest {
    auto program = new TestProgram("app").argument("<my-file:file>", "File");
    expect(NuCompletion.generate(program)).to.contain("        my_file: path # File\n");
}

@("Escape double quotes in choice values")
unittest {
    auto program = new TestProgram("app").argument("<kind:say \"hi\"|b>", "Kind");
    expect(NuCompletion.generate(program)).to.contain(`["say \"hi\"" "b"]`);
}

@("Flatten multiline descriptions in comments")
unittest {
    auto program = new TestProgram("app").option("-x, --xx", "line one\nline two");
    expect(NuCompletion.generate(program)).to.contain("        --xx(-x) # line one line two\n");
}

@("Generate single-name options without global flags")
unittest {
    auto script = NuCompletion.generate(new TestProgram("app").option("-x", "Short only").option("--yy", "Long only"));
    expect(script).to.contain("        -x # Short only\n");
    expect(script).to.contain("        --yy # Long only\n");
    expect(script).to.not.contain("--help");
    expect(script).to.not.contain("--version");
}

@("Generate dynamic option and argument completers")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("install")
        .add(Option.fromString("-r, --registry <name>", "Registry").completer((prefix) => ["npm"]))
        .add(Option.fromString("-f, --format <format:a|b>", "Format").completer((prefix) => ["c"]))
        .add(Argument.fromString("<package>", "Package").completer((prefix) => ["alpha"])));
    auto script = NuCompletion.generate(program);
    expect(script).to.contain(
        "    def \"nu-complete app install registry\" [buffer: string] {\n"
        ~ "        let prefix = ($buffer | split row \" \" | last)\n"
        ~ "        try { run-external \"app\" \"completion\" \"suggest\" \"--\" \"install:--registry\" $prefix | lines } catch { [] }\n"
        ~ "    }\n");
    expect(script.count("[buffer: string]")).to.equal(3);
    expect(script).to.not.contain("[context: string]");
    expect(script).to.contain("        --registry(-r): string@\"nu-complete app install registry\" # Registry\n");
    expect(script).to.contain("        --format(-f): string@\"nu-complete app install format\" # Format\n");
    expect(script).to.contain("        package: string@\"nu-complete app install package\" # Package\n");
    expect(script).to.contain("\"completion\" \"suggest\" \"--\" \"install:0\"");
    expect(script).to.not.contain("[\"a\" \"b\"]");
}

@("Preserve value types for dynamic completers")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("install")
        .option("--count <count:int>", "Count", (prefix) => ["1"])
        .option("--file <file:file>", "File", (prefix) => ["a.txt"])
        .option("--dir <dir:dir>", "Dir", (prefix) => ["d"]));
    auto script = NuCompletion.generate(program);
    expect(script).to.contain("--count: int@\"nu-complete app install count\" # Count\n");
    expect(script).to.contain("--file: path@\"nu-complete app install file\" # File\n");
    expect(script).to.contain("--dir: directory@\"nu-complete app install dir\" # Dir\n");
}

@("Omit dynamic completion without custom completers")
unittest {
    expect(NuCompletion.generate(completionProgram())).to.not.contain("suggest");
}

@("Generate completion history for a variadic argument")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("paths")
        .option("-r, --registry <name>", "Registry")
        .option("-v, --verbose", "Verbose")
        .argument("<root>", "Root")
        .argument("[path...]", "Path", (prefix, previous) => [prefix]));
    const script = NuCompletion.generate(program);
    expect(script).to.contain(`def "nu-complete app paths path" [place: record, token: record]`);
    expect(script).to.contain(`let options = ["-r" "--registry"]`);
    expect(script).to.contain(`for raw in ($place.command | skip 1 | drop 1)`);
    expect(script).to.contain(`if ($word != "-") and ($word | str starts-with "-") {`);
    expect(script).to.contain(`let previous = ($positionals | skip 1)`);
    expect(script).to.contain(`"completion" "suggest" "--" "paths:1" $prefix ...$previous`);
}

@("Generate completion history for repeated options and aliases")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("install")
        .option("-a, --add [item]", "Item", (prefix, previous) => [prefix])
        .option("--other [item]", "Other"));
    const script = NuCompletion.generate(program);
    expect(script).to.contain(`def "nu-complete app install add" [place: record, token: record]`);
    expect(script).to.contain(`if ($word != "-") and ($word | str starts-with "-") {`);
    expect(script).to.contain(`let aliases = ["-a" "--add"]`);
    expect(script).to.contain(`let options = ["-a" "--add" "--other"]`);
    expect(script).to.contain(`"completion" "suggest" "--" "install:--add" $prefix ...$previous`);
}

@("Generate both forms of negatable flags for Nushell")
unittest {
    auto program = new TestProgram("app").option("-a, --[no-]adopt", "Adopt");
    const script = NuCompletion.generate(program);
    expect(script).to.contain("        --adopt(-a) # Adopt\n");
    expect(script).to.contain("        --no-adopt # Adopt\n");
    expect(script).to.not.contain("--[no-]adopt");
}
