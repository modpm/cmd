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

    /** Checks whether the given flag name is present. For negatable flags, check each form separately. */
    public bool hasFlag(string name) const pure nothrow {
        return flag(name) > 0;
    }

    /** Checks whether the given flag is present. For a negatable flag, checks the positive form only. */
    public bool hasFlag(const Flag flag) const pure nothrow {
        if (flag.longName !is null)
            return hasFlag("--" ~ flag.longName);
        return hasFlag("-" ~ flag.shortName);
    }

    /** Returns the number of times the flag with the given name was passed. Counts the two forms of a negatable flag separately. */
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

    /** Returns the number of times the given flag was passed. For a negatable flag, counts the positive form only. */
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
            return hasOption("--" ~ option.longName);
        return hasOption("-" ~ option.shortName);
    }

    /**
     * Gets the first value for the option with the given name.
     *
     * Precondition: hasOption(name) must be true.
     */
    public string option(string name) const pure nothrow {
        return optionList(name).front();
    }

    /**
     * Gets all values for the option with the given name.
     *
     * Precondition: hasOption(name) must be true.
     */
    public const(string[]) optionList(string name) const pure nothrow
    in (hasOption(name), "Option '" ~ name ~ "' not found") {
        if (auto p = name in options)
            return *p;
        if (!name.startsWith("-"))
            foreach (prefix; ["-", "--"])
                if (auto p = (prefix ~ name) in options)
                    return *p;
        assert(0, "Option '" ~ name ~ "' not found");
    }

    /**
     * Gets all values for the given option.
     *
     * Precondition: hasOption(option) must be true.
     */
    public const(string[]) optionList(const Option option) const pure nothrow {
        if (option.longName !is null)
            return optionList("--" ~ option.longName);
        return optionList("-" ~ option.shortName);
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

    /**
     * Gets the first value for the argument with the given name.
     *
     * Precondition: hasArgument(name) must be true.
     */
    public string argument(string name) const pure nothrow {
        return argumentList(name).front();
    }

    /**
     * Gets all values for the argument with the given name.
     *
     * Precondition: hasArgument(name) must be true.
     */
    public const(string[]) argumentList(string name) const pure nothrow
    in (hasArgument(name), "Argument '" ~ name ~ "' not found") {
        if (auto p = name in arguments)
            return [*p];
        if (variadic !is null && !variadic.empty())
            foreach (arg; command.arguments)
                if (arg.name == name && arg.variadic)
                    return variadic;
        assert(0, "Argument '" ~ name ~ "' not found");
    }

    package void setOption(const Option option, string[] values) pure nothrow
    in (!hasOption(option), "Option '" ~ option.formattedName() ~ "' already present") {
        if (option.longName !is null)
            options["--" ~ option.longName] = values;
        if (option.shortName !is null)
            options["-" ~ option.shortName] = values;
    }

    package void setFlag(const Flag flag, uint count, bool negative = false) pure nothrow
    in (!negative || flag.negatable) {
        if (negative) {
            flags["--" ~ flag.negativeName()] = count;
            return;
        }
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
