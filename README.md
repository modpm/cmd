# cmd

[![Documentation](https://img.shields.io/badge/Documentation-blue)](https://modpm.github.io/cmd)
[![GitHub](https://img.shields.io/badge/GitHub-181717?logo=github)](https://github.com/modpm/cmd)
[![Tests CI](https://github.com/modpm/cmd/actions/workflows/test.yaml/badge.svg)](https://github.com/modpm/cmd/actions/workflows/test.yaml)
[![Version](https://img.shields.io/dub/v/cmd)](https://code.dlang.org/packages/cmd)
[![Licence](https://img.shields.io/dub/l/cmd)](https://github.com/modpm/cmd/blob/main/COPYING)
[![Score](https://img.shields.io/dub/score/cmd)](https://code.dlang.org/packages/cmd)
[![Downloads](https://img.shields.io/dub/dt/cmd)](https://code.dlang.org/packages/cmd)

A simple, intuitive library for building CLI applications in D.

[**API Reference Documentation**](https://modpm.github.io/cmd)

## Features

- **Nested subcommands** — Supports hierarchical command structures, allowing commands to contain other commands.
- **Flexible arguments** — Required (`<>`) and optional (`[]`) arguments with variadic support (`...`).
- **Rich option handling** — Supports `--option=value`, `--option value`, and grouped short flags such as `-abc`
(equivalent to `-a -b -c`), and `--` to end option parsing.
- **Automatic help generation** — Built-in help and usage text generation.
- **Value types** — `int`, `file`, `dir` and choices such as `json|yaml` for options and arguments, validated while
parsing.
- **Shell tab-completion** — Built-in bash, zsh, fish, nushell, and PowerShell script generation for tab-completions.
- **Array collection** — Repeated options are automatically collected as arrays.
- **Type-safe parsing** — Clean API for accessing parsed arguments and options.

## Quick Start

Here’s a minimal example that splits a string:

```d
import std.stdio;
import std.string;

import cmd.program;

void main(string[] argv)
{
    auto args = new Program("split")
        .description("Split a string")
        .versionString("1.0.0")
        .versionOption("--version", "Show version information")
        .helpOption("-h, --help", "Show help for command")
        .argument("<string>", "String to split")
        .option("-s, --separator <char>", "Separator character")
        .option("--first", "Return only the first element")
        .parse(argv);

    auto parts = args.argument("string").split(args.option("separator"));
    if (args.hasFlag("first"))
        writeln(parts[0]);
    else
        writeln(parts);
}
```

### Usage

```sh
$ ./split "hello,world,foo" --separator ","
["hello", "world", "foo"]

$ ./split "hello,world,foo" --separator "," --first
hello
```

**Note:** [`versionOption()`](https://modpm.github.io/cmd/cmd.program.Program.versionOption.2.html) enables a version flag for your program (e.g., `--version`), and [`helpOption()`](https://modpm.github.io/cmd/cmd.program.Program.helpOption.1.html) enables a help flag (e.g., `-h` or `--help`). When specified, these flags are handled automatically: the library will print the version or help message and exit.

## Options and Flags

Use [`option()`](https://modpm.github.io/cmd/cmd.command.Command.option.html) to add named parameters to your commands:

### Option Types

```d
ParsedArgs args = new Program("example")
    // Required option - user must provide a value
    .option("-t, --target <name>", "Target name")

    // Optional with default value
    .option("-p, --port [number]", "Port number", "8080")

    // Optional without default
    .option("-c, --config [file]", "Configuration file")

    // Boolean flag - without a parameter
    .option("--verbose", "Enable verbose output")
    .option("-q, --quiet", "Suppress output")

    // Negatable flag
    .option("-a, --[no-]adopt", "Adopt existing resources")

    .parse(argv);
```

A negatable flag uses the `--[no-]name` syntax, optionally with a short alias. The example above accepts
`-a` and `--adopt` as aliases, and `--no-adopt` as the opposing form. The positive and negative forms are
mutually exclusive, but either form may be repeated. Use `args.hasFlag("adopt")` and `args.hasFlag("no-adopt")`
to check the forms independently; `args.flag()` counts occurrences of each form.
If neither form is supplied, both counts are zero. Negation is not supported by value-taking options or automatic
help and version flags.

### Environment Variables

An option can fall back to an environment variable when it is not given. The command line takes precedence, then the
environment variable, then the default value. An empty variable counts as not set.

```d
program.add(Option.fromString("-r, --registry <name>", "Registry").env("MYAPP_REGISTRY"));
```

### Accessing Values

Please see the API reference page for [`ParsedArgs`](https://modpm.github.io/cmd/cmd.parsed_args.ParsedArgs.html).

`option()` and `optionList()` require the option to be present in the parsed arguments. Use `hasOption()` before accessing an optional option that may be absent. Violating this precondition is a programming error, not a recoverable exception; contract checks may be disabled in release builds.

```d
// Get option value (first occurrence)
const string target = args.option("target");
const string port = args.option("port");


// Get all values for repeated options
// const string[] targets = args.optionList("target");

// Check if optional option is present
if (args.hasOption("--config")) {
    const string config = args.option("--config");
    // ...
}

// Check boolean flags
if (args.hasFlag("verbose"))
    writeln("Verbose mode enabled");
const bool quiet = args.hasFlag("-q");
```

You can access options using:
- `option("target")` - access by long name (explicit for long names)
- `option("t")` - access by short name (implicit, could be ambiguous)
- `option("-t")` - access by short name (explicit)
- `option("--target")` - access by long name (explicit, stylistic)

(also applies for `hasOption()`, `hasFlag()`, etc.)

## Arguments

Use [`argument()`](https://modpm.github.io/cmd/cmd.command.Command.argument.html) to add positional arguments that users provide in order:

```d
new Program("file-processor")
    .argument("<input>", "Input file path")    // Required
    .argument("[output]", "Output file path")  // Optional
```

### Variadic Arguments

Variadic (rest) arguments can be added as the last argument in your command to accept multiple values. Optional variadic `[files...]` accepts ≥ 0 values, required variadic `<files...>` needs ≥ 1.

```d
new Program("search")
    // …
    .argument("<files...>", "Files to search")
```

### Accessing Arguments

`argument()` and `argumentList()` require the argument to be present in the parsed arguments. Use `hasArgument()` before accessing an optional argument, including a variadic argument with no values. The same precondition rules as for options apply.

```d
const string inputFile = args.argument("input");

// Check if optional argument was provided
if (args.hasArgument("output")) {
    const string outputFile = args.argument("output");
}

// Get all values of variadic
const string[] files = args.argumentList("files");
```


**Note:** Required arguments after optional ones are technically allowed, but behave counter-intuitively and ambiguously for the user. It is strongly recommended not to use optional positional arguments before required ones—consider re-ordering the arguments, or using named parameters (options).

## Value Types

Options and positional arguments can declare a value type after the name:

```d
new Program("serve")
    .option("-p, --port <number:int>", "Port number")
    .option("--format [format:json|yaml|toml]", "Output format", "json")
    .option("--config [path:file]", "Configuration file")
    .argument("<root:dir>", "Document root")
    .argument("[ids:int...]", "Identifiers")
```

- `string` — any value (default)
- `file`, `dir` — any value
- `int` — integer of any size, without leading zeros
- `a|b|c` — one of the listed values

Integers and choices are validated while parsing.

## Working with Subcommands

Build complex CLI applications with nested subcommands using [`command()`](https://modpm.github.io/cmd/cmd.command.Command.command.html). Here’s an example with basic subcommands.

```d
import std.stdio;
import std.string;

import cmd.program;
import cmd.command;

void main(string[] args)
{
    new Program("subcommands")
        .description("A CLI application with subcommands")
        .versionString("1.0.0")
        .helpOption("-h, --help", "Show help for command")
        .command(new Command("split")
            .description("Split a string")
            .argument("<string>", "String to split")
            .option("-s, --separator <char>", "Separator character")
            .action((args) {
                auto parts = args.argument("string").split(args.option("separator"));
                writeln(parts);
                return 0;
            })
        )
        .command(new Command("greet")
            .description("Greet someone")
            .argument("<name>", "Name of the person to greet")
            .option("--excited", "Add excitement to the greeting")
            .action((args) {
                auto msg = "Hello, " ~ args.argument("name");
                if (args.hasFlag("excited"))
                    msg ~= "!!!";
                writeln(msg);
                return 0;
            })
        )
        .run(args);
}
```

### Usage

```sh
./subcommands split "hello,world" --separator ","
./subcommands greet Alice --excited
./subcommands split --help  # Shows help for the split subcommand
```

**Important:** A command cannot have both subcommands and arguments. Choose one pattern per command level.

Commands can be nested endlessly.

## Custom Command Classes

Create modular command implementations by extending [`Command`](https://modpm.github.io/cmd/cmd.command.Command.html) (or [`Program`](https://modpm.github.io/cmd/cmd.program.Program.html)):

```d
module modular.commands.greet;

import std.stdio;

import cmd.command;
import cmd.parsed_args;

class GreetCommand : Command
{
    public this()
    {
        super("greet")
            .description("Greet someone")
            .argument("<name>", "Name of the person to greet")
            .option("--excited", "Add excitement to the greeting")
            .action(&execute);
    }

    private int execute(ParsedArgs args)
    {
        auto msg = "Hello, " ~ args.argument("name");
        if (args.hasFlag("excited"))
            msg ~= "!!!";
        writeln(msg);
        return 0;
    }
}
```

### Integration
```d
// …
import modular.commands.greet;
import cmd.program;

void main(string[] args)
{
    new Program("modular")
        .command(new GreetCommand())
        .run(args);
}
```

## Built-in Help Command

Enable `help` as a subcommand using [`HelpCommand`](https://modpm.github.io/cmd/cmd.commands.help.HelpCommand.html):

```d
// …
import cmd.commands.help;

new Program("myapp")
    .description("My CLI application")
    .command(new Command("deploy").description("Deploy the application"))
    .command(new Command("status").description("Check application status"))
    .command(new HelpCommand())  // Adds the built-in ‘help’ subcommand
    .run(args);
```

### Usage

```sh
myapp help         # Show help for program
myapp help deploy  # Show help for deploy command
```

## Shell Completion

Add [`CompletionCommand`](https://modpm.github.io/cmd/cmd.commands.completion.CompletionCommand.html) to provide a `completion` command that generates completion scripts:

```d
// …
import cmd.commands.completion;

new Program("myapp")
    .command(new CompletionCommand())
    .run(args);
```

```sh
source <(myapp completion generate [shell])
```

Subcommands, flags, options and arguments are completed. Values are completed by [type](#value-types): choices are listed, `file` and `dir` use the shell's file and directory completion.

Other values can be suggested by a function. It receives the typed prefix and returns candidates, which the shell filters:

```d
command.argument("<branch>", "Branch to check out", prefix => listBranches(prefix));
```

`Option` and `Argument` provide the same through `completer`.

For variadic arguments and repeatable options, a completion function can also receive the values already entered
for that parameter:

```d
command.argument("[path...]", "Path", (string prefix, const(string)[] previous) {
    return listChildren(previous, prefix);
});
```

For options, both short and long spellings contribute to the same history:

```d
command.option("-a, --add [item]", "Items to add", (string prefix, const(string)[] previous) {
    return availableItems.filter!(item => !previous.canFind(item)).array();
});
```

`previous` contains completed values of the same parameter in order, excluding the current prefix, other parameters,
flags, default values and environment-variable fallbacks. For example, `app -a foo --add=bar -a b<TAB>` passes
`"b"` as the prefix and `["foo", "bar"]` as the previous values.
The two-parameter overload is also available on `Argument.completer` and `Option.completer`. Existing one-parameter
completion functions continue to work unchanged. Context-aware Nushell completion requires Nushell 0.116 or later.
Regenerate shell completion scripts to use the new overload.

## Error Handling

The library provides clear error messages for common mistakes during args parsing and exits with status code `2`:

```
error: unknown command 'unknown-command'
error: missing value for option '--target'
error: unknown option '--invalid-option'
error: unknown option '--vrbos', did you mean '--verbose'?
error: unexpected argument 'extra'
error: missing required option '-t, --target <name>'
error: missing required argument 'input'
error: invalid value 'foo' for option '--port': expected an integer
error: invalid value 'html' for option '--type': expected one of: json, yaml, toml
```

You can also trigger custom errors in your command actions using the [`error(string)`](https://modpm.github.io/cmd/cmd.command.Command.error.1.html) and [`noreturn error(string, int)`](https://modpm.github.io/cmd/cmd.command.Command.error.2.html) methods on `Command`:

```d
.action((args) {
    if (someCondition) {
        args.command.error("error message");     // Does not exit (only prints error)
        // or
        args.command.error("error message", 1);  // Exits with status
    }
    return 0;
});
```

The `error` methods can be overridden to customise the error format.

## Licence

Copyright © 2025–2026 Zefir Kirilov.

This project is licenced under the [GPL-3.0](https://github.com/modpm/cmd/blob/main/COPYING) licence.
