module cmd.completions.pwsh_test;

import std.algorithm : count;

import fluent.asserts;

import cmd.argument;
import cmd.completions.pwsh;
import cmd.option;
import cmd.program;
import cmd.test_support;

@("Generate and register a PowerShell completion script")
unittest {
    auto script = PwshCompletion.generate(completionProgram());
    expect(script).to.startWith("# PowerShell completion for my-app\n");
    expect(script).to.contain("Register-ArgumentCompleter -Native -CommandName 'my-app' -ScriptBlock {");
    expect(script).to.contain("$versionNames = @('--version')");
    foreach (placeholder; ["@PROGRAM@", "@NAME@", "@DATA@", "@VALUES@", "@VERSION@"])
        expect(script).to.not.contain(placeholder);
}

@("Omit version names when version is not configured")
unittest {
    auto script = PwshCompletion.generate(new TestProgram("app").command(new TestCommand("go")));
    expect(script).to.contain("$versionNames = @()");
}

@("Generate completion data for the command hierarchy")
unittest {
    auto script = PwshCompletion.generate(completionProgram());
    expect(script).to.contain("$data = @{\n    '' = @{\n");
    expect(script).to.contain("    'serve' = @{\n");
    expect(script).to.contain("    'remote' = @{\n");
    expect(script).to.contain("    'remote add' = @{\n");
    expect(script).to.contain("    'remote rm' = @{\n");
}

@("Escape quotes in command descriptions")
unittest {
    auto script = PwshCompletion.generate(completionProgram());
    expect(script).to.contain("            'serve' = 'Serve files, it''s ''quoted'''\n");
    expect(script).to.contain("            'remote' = 'Manage remotes'\n");
    expect(script).to.contain("            'rm' = 'rm'\n");
}

@("Include global flags and local options with descriptions")
unittest {
    auto script = PwshCompletion.generate(completionProgram());
    expect(script.count("            '--help' = 'Show help'\n")).to.equal(5);
    expect(script.count("            '-h' = 'Show help'\n")).to.equal(5);
    expect(script.count("            '--version' = 'Show version'\n")).to.equal(5);
    expect(script).to.contain("            '--verbose' = 'Verbose'\n");
    expect(script).to.contain("            '-p' = 'Port'\n");
    expect(script).to.contain("            '--port' = 'Port'\n");
}

@("Generate empty ordered maps for missing definitions")
unittest {
    auto script = PwshCompletion.generate(completionProgram());
    expect(script).to.contain("        Subs = [ordered]@{}\n        Flags = [ordered]@{\n");
    expect(script).to.contain("        Opts = [ordered]@{}\n");
}

@("Generate typed option and argument completion rules")
unittest {
    auto script = PwshCompletion.generate(completionProgram());
    expect(script).to.contain("'serve:--format' = @('words', 'json', 'yaml')");
    expect(script).to.contain("'serve:--config' = @('file')");
    expect(script).to.contain("'serve:--root' = @('dir')");
    expect(script).to.contain("'serve:0' = @('dir')");
    expect(script).to.contain("'remote rm:0' = @('words', 'a', 'b')");
    expect(script).to.not.contain("'serve:--port'");
    expect(script).to.not.contain("'serve:-p'");
    expect(script).to.not.contain("'serve:--name'");
    expect(script).to.not.contain("'serve:*'");
    expect(script).to.not.contain("'remote add:0'");
}

@("Complete variadic file arguments")
unittest {
    auto program = new TestProgram("app").argument("<files:file...>", "Files");
    expect(PwshCompletion.generate(program)).to.contain("':*' = @('file')");
}

@("Flatten multiline descriptions")
unittest {
    auto program = new TestProgram("app").option("-x, --xx", "line one\nline two");
    expect(PwshCompletion.generate(program)).to.contain("'--xx' = 'line one line two'");
}

@("Escape typographic quotation marks")
unittest {
    auto program = new TestProgram("app").option("-x, --xx", "it’s ‘fancy’");
    expect(PwshCompletion.generate(program)).to.contain("'it’’s ‘‘fancy’’'");
}

@("Generate single-name flags without global flags")
unittest {
    auto script = PwshCompletion.generate(new TestProgram("app").option("-x", "Short only").option("--yy", "Long only"));
    expect(script).to.contain("'-x' = 'Short only'");
    expect(script).to.contain("'--yy' = 'Long only'");
    expect(script).to.not.contain("'--help'");
}

@("Generate dynamic option and argument completers")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("install")
        .add(Option.fromString("-r, --registry <name>", "Registry").completer((prefix) => ["npm"]))
        .add(Option.fromString("-f, --format <format:a|b>", "Format").completer((prefix) => ["c"]))
        .add(Argument.fromString("<package>", "Package").completer((prefix) => ["alpha"])));
    auto script = PwshCompletion.generate(program);
    expect(script).to.contain("'install:-r' = @('dynamic', 'install:--registry')");
    expect(script).to.contain("'install:--registry' = @('dynamic', 'install:--registry')");
    expect(script).to.contain("'install:--format' = @('dynamic', 'install:--format')");
    expect(script).to.contain("'install:0' = @('dynamic', 'install:0')");
    expect(script).to.contain("@(& 'app' completion suggest -- $spec[1] $prefix 2>$null)");
    expect(script).to.not.contain("'words', 'a', 'b'");
}

@("Omit dynamic completion without custom completers")
unittest {
    expect(PwshCompletion.generate(completionProgram())).to.not.contain("@('dynamic'");
}

@("Generate completion history for a variadic argument")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("paths")
        .option("-r, --registry <name>", "Registry")
        .option("-v, --verbose", "Verbose")
        .argument("<root>", "Root")
        .argument("[path...]", "Path", (prefix, previous) => [prefix]));
    const script = PwshCompletion.generate(program);
    expect(script).to.contain("'paths:*' = @('variadic', 'paths:1', '1')");
    expect(script).to.contain(`if ($w.Length -gt 1 -and $w.StartsWith('-')) {`);
    expect(script).to.contain(`elseif (-not $ended -and $wordToComplete.StartsWith('-')) {`);
    expect(script).to.contain("$positionals += ,$w");
    expect(script).to.contain("completion suggest -- $spec[1] $prefix @previous");
}

@("Generate completion history for repeated options and aliases")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("install")
        .option("-a, --add [item]", "Item", (prefix, previous) => [prefix])
        .option("--other [item]", "Other"));
    const script = PwshCompletion.generate(program);
    expect(script).to.contain("'install:-a' = @('repeated', 'install:--add', '-a', '--add')");
    expect(script).to.contain("'install:--add' = @('repeated', 'install:--add', '-a', '--add')");
    expect(script).to.contain(`$aliases -ccontains $optionNames[$i]`);
}

@("Generate both forms of negatable flags for PowerShell")
unittest {
    auto program = new TestProgram("app").option("-a, --[no-]adopt", "Adopt");
    const script = PwshCompletion.generate(program);
    foreach (name; ["-a", "--adopt", "--no-adopt"])
        expect(script).to.contain("            '" ~ name ~ "' = 'Adopt'\n");
    expect(script).to.not.contain("--[no-]adopt");
}
