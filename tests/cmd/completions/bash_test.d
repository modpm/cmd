module cmd.completions.bash_test;

import std.algorithm : count;

import fluent.asserts;

import cmd.argument;
import cmd.completions.bash;
import cmd.option;
import cmd.program;
import cmd.test_support;

@("Generate and register a complete Bash script")
unittest {
    auto script = BashCompletion.generate(completionProgram());
    expect(script).to.startWith("# bash completion for my-app\n");
    expect(script).to.contain("complete -F _my_app 'my-app'");
    foreach (placeholder; ["@PROGRAM@", "@FN@", "@NAME@", "@LOAD@", "@OPTION@", "@ARGUMENT@", "@VERSION@"])
        expect(script).to.not.contain(placeholder);
}

@("Sanitise program names for Bash functions")
unittest {
    auto script = BashCompletion.generate(new TestProgram("my.app-2").command(new TestCommand("go")));
    expect(script).to.contain("_my_app_2_load()");
    expect(script).to.contain("complete -F _my_app_2 'my.app-2'");
}

@("Generate completion data for the command hierarchy")
unittest {
    auto script = BashCompletion.generate(completionProgram());
    expect(script).to.contain(
        "'')\n            subs='serve remote'\n            flags='-h --help --version -q --quiet'\n            opts=''\n");
    expect(script).to.contain(
        "'serve')\n            subs=''\n            flags='-h --help --version -v --verbose'\n"
        ~ "            opts='-p --port --format --config --root --name'\n");
    expect(script).to.contain("'remote')\n            subs='add rm'\n");
    expect(script).to.contain("'remote add')\n            subs=''\n");
    expect(script).to.contain("'remote rm')\n            subs=''\n");
}

@("Include global help and version flags")
unittest {
    auto script = BashCompletion.generate(completionProgram());
    expect(script.count("--help")).to.equal(5);
    expect(script.count("--version")).to.equal(6);
}

@("Handle commands without options")
unittest {
    auto script = BashCompletion.generate(new TestProgram("app").command(new TestCommand("go")));
    expect(script).to.contain("subs='go'\n            flags=''\n            opts=''\n");
    expect(script).to.contain("[[ \"  \" == *\" $w \"* ]] && return 0");
}

@("Recognise the version flag during completion")
unittest {
    auto script = BashCompletion.generate(completionProgram());
    expect(script).to.contain("[[ \" --version \" == *\" $w \"* ]] && return 0");
}

@("Generate typed option completion rules")
unittest {
    auto script = BashCompletion.generate(completionProgram());
    expect(script).to.contain("'serve:--format') kind=words; values='json yaml' ;;");
    expect(script).to.contain("'serve:--config') kind=file ;;");
    expect(script).to.contain("'serve:--root') kind=dir ;;");
    expect(script).to.not.contain("'serve:--port'");
    expect(script).to.not.contain("'serve:-p'");
    expect(script).to.not.contain("'serve:--name'");
}

@("Complete file options through either alias")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("go")
        .option("-f, --file [path:file]", "File"));
    auto script = BashCompletion.generate(program);
    expect(script).to.contain("'go:-f'|'go:--file') kind=file ;;");
}

@("Generate positional argument completion rules")
unittest {
    auto script = BashCompletion.generate(completionProgram());
    expect(script).to.contain("'serve')\n            case \"$2\" in\n                0) kind=dir ;;\n                *) ;;\n");
    expect(script).to.contain("'remote rm')\n            case \"$2\" in\n                0) kind=words; values='a b' ;;\n");
    expect(script).to.not.contain("'remote add')\n            case");
}

@("Complete variadic file arguments")
unittest {
    auto program = new TestProgram("app").argument("<files:file...>", "Files");
    auto script = BashCompletion.generate(program);
    expect(script).to.contain("'')\n            case \"$2\" in\n                *) kind=file ;;\n");
}

@("Generate dynamic option and argument completers")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("install")
        .add(Option.fromString("-r, --registry <name>", "Registry").completer((prefix) => ["npm"]))
        .add(Option.fromString("-f, --format <format:a|b>", "Format").completer((prefix) => ["c"]))
        .add(Argument.fromString("<package>", "Package").completer((prefix) => ["alpha"])));
    auto script = BashCompletion.generate(program);
    expect(script).to.contain("'install:-r'|'install:--registry') kind=dynamic; parameter='install:--registry' ;;");
    expect(script).to.contain("'install:-f'|'install:--format') kind=dynamic; parameter='install:--format' ;;");
    expect(script).to.not.contain("kind=words; values=");
    expect(script).to.contain("'install')\n            case \"$2\" in\n                0) kind=dynamic; parameter='install:0' ;;\n");
    expect(script).to.contain("<('app' completion suggest -- \"$parameter\" \"$prefix\" 2>/dev/null)");
}

@("Omit dynamic completion without custom completers")
unittest {
    expect(BashCompletion.generate(completionProgram())).to.not.contain("kind=dynamic");
}

@("Generate completion history for a variadic argument")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("paths")
        .option("-r, --registry <name>", "Registry")
        .option("-v, --verbose", "Verbose")
        .argument("<root>", "Root")
        .argument("[path...]", "Path", (prefix, previous) => [prefix]));
    const script = BashCompletion.generate(program);
    expect(script).to.contain("*) kind=variadic; parameter='paths:1'; start=1 ;;");
    expect(script).to.contain(`if [[ $w == -?* ]]; then`);
    expect(script).to.contain(`elif ((!end)) && [[ $cur == -* ]]; then`);
    expect(script).to.contain(`positionals+=("$w")`);
    expect(script).to.contain(`previous=("${positionals[@]:start}")`);
    expect(script).to.contain(`completion suggest -- "$parameter" "$prefix" "${previous[@]}"`);
}

@("Generate completion history for repeated options and aliases")
unittest {
    auto program = new TestProgram("app").command(new TestCommand("install")
        .option("-a, --add [item]", "Item", (prefix, previous) => [prefix])
        .option("--other [item]", "Other"));
    const script = BashCompletion.generate(program);
    expect(script).to.contain("'install:-a'|'install:--add') kind=repeated; parameter='install:--add'; aliases='-a --add' ;;");
    expect(script).to.contain(`option_values+=("${w#*=}")`);
    expect(script).to.contain(`previous+=("${option_values[i]}")`);
}

@("Generate both forms of negatable flags for Bash")
unittest {
    auto program = new TestProgram("app").option("-a, --[no-]adopt", "Adopt");
    const script = BashCompletion.generate(program);
    expect(script).to.contain("flags='-a --adopt --no-adopt'");
    expect(script).to.not.contain("--[no-]adopt");
}
