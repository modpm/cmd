module cmd.parsed_args;

import std.array;
import std.string : startsWith;

import cmd.argument;
import cmd.command;
import cmd.flag;
import cmd.option;
import cmd.program;

/** Represents parsed command-line arguments for a command. */
public final @safe class ParsedArgs {
    /** Command associated with the parsed arguments. */
    public const Command command;

    /** Program associated with the parsed arguments. */
    public const Program program;

    private uint[string] flags;
    private string[][string] options;
    private string[string] arguments;
    package string[] variadic;

    package this(const Command command, const Program program) pure nothrow @nogc {
        this.command = command;
        this.program = program;
    }

    /** Checks whether the given flag name is present. */
    public bool hasFlag(string name) const pure nothrow {
        return this.flag(name) > 0;
    }

    /** Checks whether the given flag is present. */
    public bool hasFlag(Flag flag) const pure nothrow {
        if (flag.longName !is null)
            return this.hasFlag("--" ~ flag.longName);
        return this.hasFlag("-" ~ flag.shortName);
    }

    /** Returns the number of times the flag with the given name was passed. */
    public uint flag(string name) const pure nothrow {
        if (auto p = name in flags)
            return *p;
        if (name.startsWith("-"))
            return 0;
        foreach (prefix; ["-", "--"])
            if (auto p = prefix ~ name in flags)
                return *p;
        return 0;
    }

    /** Returns the number of times the given flag was passed. */
    public uint flag(const Flag flag) const pure nothrow {
        if (flag.longName !is null)
            return this.flag("--" ~ flag.longName);
        return this.flag("-" ~ flag.shortName);
    }

    /** Checks whether an option with the given name is present. */
    public bool hasOption(string name) const pure nothrow {
        return name in options || (!name.startsWith("-") && ("-" ~ name in options || "--" ~ name in options));
    }

    /** Checks whether the given option is present. */
    public bool hasOption(const Option option) const pure nothrow {
        if (option.longName !is null)
            return this.hasOption("--" ~ option.longName);
        return this.hasOption("-" ~ option.shortName);
    }

    /** Gets the first value for the option with the given name. */
    public string option(string name) const pure nothrow {
        return this.optionList(name).front();
    }

    /** Gets all values for the option with the given name. */
    public const(string[]) optionList(string name) const pure nothrow {
        auto p = name in options;
        if (p is null && !name.startsWith("-"))
            foreach (prefix; ["-", "--"])
                if ((p = (prefix ~ name) in options) !is null)
                    break;
        assert(p !is null, "Option '" ~ name ~ "' not found");
        return *p;
    }

    /** Gets all values for the given option. */
    public const(string[]) optionList(Option option) const pure nothrow {
        if (option.shortName !is null)
            return this.optionList("-" ~ option.shortName);
        return this.optionList("--" ~ option.longName);
    }

    /** Checks whether an argument with the given name is present. */
    public bool hasArgument(string name) const pure nothrow @nogc {
        if (name in arguments)
            return true;

        if (variadic is null || variadic.empty())
            return false;

        foreach (arg; command.arguments)
            if (arg.name == name && arg.variadic)
                return true;

        return false;
    }

    /** Checks whether the given argument is present. */
    public bool hasArgument(const Argument argument) const pure nothrow @nogc {
        return hasArgument(argument.name);
    }

    /** Gets the first value for the argument with the given name. */
    public string argument(string name) const pure nothrow {
        return argumentList(name).front();
    }

    /** Gets all values for the argument with the given name. */
    public const(string[]) argumentList(string name) const pure nothrow {
        const(string)[] result;

        if (auto p = name in arguments)
            result = [*p];
        else if (variadic !is null && !variadic.empty())
            foreach (arg; command.arguments)
                if (arg.name == name && arg.variadic) {
                    result = variadic;
                    break;
                }

        assert(result !is null, "Argument '" ~ name ~ "' not found");
        return result;
    }

    package void setOption(const Option option, string[] values) pure nothrow
    in (!hasOption(option), "Option '" ~ option.formattedName() ~ "' already present") {
        if (option.longName !is null)
            options["--" ~ option.longName] = values;
        if (option.shortName !is null)
            options["-" ~ option.shortName] = values;
    }

    package void setFlag(const Flag flag, uint count) pure nothrow {
        if (flag.longName !is null)
            flags["--" ~ flag.longName] = count;
        if (flag.shortName !is null)
            flags["-" ~ flag.shortName] = count;
    }

    package void setArgument(const Argument argument, string value) pure nothrow
    in (!hasArgument(argument), "Argument '" ~ argument.name ~ "' already present") {
        arguments[argument.name] = value;
    }

    package void setArgumentList(string[] values) pure nothrow @nogc
    in (variadic is null || variadic.empty(), "Argument list already set") {
        variadic = values;
    }
}
