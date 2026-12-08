module cmd.command;

import core.stdc.stdlib;
import std.algorithm.comparison : max;
import std.algorithm.iteration : map;
import std.algorithm.searching : any, canFind, countUntil;
import std.algorithm.sorting : sort;
import std.array;
import std.process : environment;
import std.range : repeat;
import std.stdio;
import std.string;
import std.typecons : rebindable, Rebindable;
import std.utf : byCodeUnit, byUTF, UseReplacementDchar;

import cmd.ansi;
import cmd.argument;
import cmd.document;
import cmd.flag;
import cmd.option;
import cmd.parsed_args;
import cmd.program;
import cmd.value_type;

/** Represents a command-line command. */
public @safe class Command {
    private immutable string name_;
    private string description_;
    package(cmd) Flag[] flags;
    package(cmd) Option[] options;
    package(cmd) Argument[] arguments;
    package(cmd) Command[] subcommands;

    /** Chain of commands leading to this command. */
    public Command[] chain = null;
    private int delegate(ParsedArgs) @system action_;

    /**
     * Constructs a new command with the given name.
     *
     * Precondition: The name must be non-empty.
     *
     * Params:
     *   name = Name of the command.
     */
    public this(string name) pure nothrow @nogc
    in (!name.empty(), "Command name must be non-empty") {
        name_ = name;
        action_ = (args) => args.command.printHelp();
    }

    private static size_t levenshteinDistance(const(dchar)[] a, const(dchar)[] b) pure nothrow {
        if (a == b)
            return 0;

        if (a.length < b.length) {
            const tmp = a;
            a = b;
            b = tmp;
        }

        if (b.empty())
            return a.length;

        auto row = new size_t[b.length + 1];

        foreach (j; 0 .. row.length)
            row[j] = j;

        foreach (i; 0 .. a.length) {
            size_t diagonal = row[0];
            row[0] = i + 1;

            foreach (j; 0 .. b.length) {
                const above = row[j + 1];
                const deletion = above + 1;
                const insertion = row[j] + 1;
                const substitution = diagonal + (a[i] != b[j]);

                const best = deletion < insertion
                    ? deletion : insertion;

                row[j + 1] = best < substitution
                    ? best : substitution;

                diagonal = above;
            }
        }

        return row[$ - 1];
    }

    private static string didYouMean(string typed, const(string)[] candidates) pure {
        if (candidates.empty())
            return "";

        const typedCodePoints = typed.byUTF!(dchar, UseReplacementDchar.no).array();
        string closest;
        size_t closestDistance = size_t.max;
        foreach (candidate; candidates) {
            const candidateCodePoints = candidate.byUTF!(dchar, UseReplacementDchar.no).array();
            const distance = levenshteinDistance(typedCodePoints, candidateCodePoints);
            if (distance < closestDistance) {
                closest = candidate;
                closestDistance = distance;
            }
        }
        if (closest is null || closestDistance > max(1, typed.stripLeft("-").length / 2))
            return "";
        return ", did you mean '" ~ closest ~ "'?";
    }

    /** Gets the name of the command. */
    public string name() const pure nothrow @nogc {
        return name_;
    }

    /** Sets the description of the command */
    public Self description(this Self)(string description) pure nothrow @nogc {
        description_ = description;
        return cast(Self) this;
    }

    /** Gets the description of the command */
    public string description() const pure nothrow @nogc {
        return description_;
    }

    /**
     * Searches for a subcommand with the specified name.
     *
     * This function can search either the immediate subcommands of this command
     * or recursively within a specified subcommand tree.
     *
     * Params:
     *   name  = The name of the subcommand to search for.
     *   root  = Optional. The command node to start the search from.
     *           - If `null`, the search is performed only among this command’s immediate subcommands.
     *           - If non-`null`, the search is recursive starting from `root` and checks all nested subcommands.
     *
     * Returns:
     *   The first `Command` matching the specified name, or `null` if no match is found.
     */
    public const(Command) findCommand(string name, const(Command) root = null) const pure nothrow @nogc {
        if (root !is null && root.name() == name) return root;
        foreach (cmd; root is null ? subcommands : root.subcommands) {
            if (cmd.name() == name)
                return cmd;

            if (root is null)
                continue;

            const Command found = findCommand(name, cmd);
            if (found !is null) return found;
        }
        return null;
    }

    private string[] longNames(const(Program) program) const pure nothrow {
        const(Flag)[] all = cast(const(Flag)[]) flags ~ cast(const(Flag)[]) options;
        if (program.helpOption() !is null)
            all ~= program.helpOption();
        if (program.versionOption() !is null)
            all ~= program.versionOption();
        string[] names;
        foreach (flag; all) {
            if (flag.longName !is null)
                names ~= "--" ~ flag.longName;
            if (flag.negatable)
                names ~= "--" ~ flag.negativeName();
        }
        return names;
    }

    private static struct OptionToken {
        public string name;
        public ptrdiff_t equalsIndex;

        public static bool isOption(string arg) pure nothrow @nogc {
            return arg.length > 1 && arg[0] == '-';
        }

        public this(string arg) pure nothrow @nogc {
            equalsIndex = arg.indexOf('=');
            name = equalsIndex >= 0 ? arg[0..equalsIndex] : arg;
        }

        public bool isCombined() const pure nothrow @nogc {
            return name.length > 2 && name[0] == '-' && name[1] != '-';
        }

        public auto shortNames() const pure nothrow {
            return name[1..$].byCodeUnit.map!(c => "-" ~ c);
        }
    }

    private noreturn unknownOption(string name, const(Program) program, string commandPath = null, bool suggest = true) const {
        string message = "unknown option '" ~ name ~ "'";
        if (commandPath !is null)
            message ~= " for command '" ~ commandPath ~ "'";
        if (suggest && name.startsWith("--"))
            message ~= didYouMean(name, longNames(program));
        program.error(message, 2);
    }

    private const(Option) findOption(string query) const pure nothrow @nogc {
        foreach (opt; options)
            if (opt.matches(query))
                return opt;
        return null;
    }

    private const(Flag) findFlag(string query) const pure nothrow @nogc {
        foreach (flag; flags)
            if (flag.matches(query))
                return flag;
        return null;
    }

    private const(Argument) findArgument(string query) const pure nothrow @nogc {
        foreach (arg; arguments)
            if (arg.name == query)
                return arg;
        return null;
    }

    private bool containsCommand(const(Command) command) const pure nothrow @nogc {
        if (this is command)
            return true;
        foreach (cmd; subcommands)
            if (cmd.containsCommand(command))
                return true;
        return false;
    }

    private const(Flag) findDeclaredOption(string name) const pure nothrow @nogc {
        foreach (flag; flags)
            if (flag.hasName(name))
                return flag;
        foreach (option; options)
            if (option.hasName(name))
                return option;
        return null;
    }

    package const(Flag) findDeclaredOptionInSubtree(string name) const pure nothrow @nogc {
        if (auto option = findDeclaredOption(name))
            return option;
        foreach (cmd; subcommands)
            if (auto option = cmd.findDeclaredOptionInSubtree(name))
                return option;
        return null;
    }

    private const(Program) rootProgram() const pure nothrow @nogc {
        return chain.empty() ? null : cast(const Program) chain[0];
    }

    private const(Flag) findConflictingOption(string name) const pure nothrow @nogc {
        if (auto option = findDeclaredOption(name))
            return option;
        auto program = rootProgram();
        if (program is null)
            return null;
        auto help = program.helpOption();
        if (help !is null && help.hasName(name))
            return help;
        auto versionFlag = program.versionOption();
        return versionFlag !is null && versionFlag.hasName(name) ? versionFlag : null;
    }

    private string conflictingGlobalOptionName(const(Command) cmd) const pure nothrow {
        auto program = rootProgram();
        if (program is null)
            return null;
        const(Flag)[2] globalFlags = [program.helpOption(), program.versionOption()];
        foreach (flag; globalFlags) {
            if (flag is null)
                continue;
            if (cmd.findDeclaredOptionInSubtree(flag.shortName) !is null)
                return flag.prefixedName(flag.shortName);
            if (cmd.findDeclaredOptionInSubtree(flag.longName) !is null)
                return flag.prefixedName(flag.longName);
        }
        return null;
    }

    private void link(Command[] parent) pure nothrow {
        chain = parent ~ this;
        foreach (cmd; subcommands)
            cmd.link(chain);
    }

    /**
     * Adds a subcommand.
     *
     * Precondition: The subcommand must not be null or already have a command chain, and adding it must not
     * create a circular command hierarchy. This command must have no arguments or subcommand with the same name.
     * No flag or option name in the subcommand subtree may clash with a global help or version flag.
     */
    public Self add(this Self)(Command cmd) pure nothrow
    in (cmd.chain is null, "Subcommand already has a command chain")
    in (!cmd.containsCommand(this), "Cannot create a circular command hierarchy")
    in (arguments.empty(), "Cannot add subcommands to a command that has arguments")
    in (findCommand(cmd.name()) is null, "Command '" ~ cmd.name() ~ "' already exists")
    in (conflictingGlobalOptionName(cmd) is null,
        "Option '" ~ conflictingGlobalOptionName(cmd) ~ "' already exists") {
        cmd.link(chain);
        subcommands ~= cmd;
        return cast(Self) this;
    }

    /// Ditto
    public Self command(this Self)(Command cmd) pure nothrow {
        return cast(Self) this.add(cmd);
    }

    /**
     * Adds an option.
     *
     * Precondition: The option must not be null. Neither of its names may clash with any flag or option name
     * in this command or with a global help or version flag, regardless of short or long name prefixes.
     */
    public Self add(this Self)(Option option) pure nothrow
    in (findConflictingOption(option.shortName) is null,
        "Option '" ~ findConflictingOption(option.shortName).prefixedName(option.shortName) ~ "' already exists")
    in (findConflictingOption(option.longName) is null,
        "Option '" ~ findConflictingOption(option.longName).prefixedName(option.longName) ~ "' already exists") {
        options ~= option;
        return cast(Self) this;
    }

    /// Ditto
    public Self option(this Self)(Option option) pure nothrow {
        return cast(Self) this.add(option);
    }

    /**
     * Adds a flag.
     *
     * Precondition: The flag must not be null. None of its names (including the negative name if negatable)
     * may clash with any flag or option name in this command or with a global help or version flag,
     * regardless of short or long name prefixes.
     */
    public Self add(this Self)(Flag flag) pure nothrow
    in (findConflictingOption(flag.shortName) is null,
        "Option '" ~ findConflictingOption(flag.shortName).prefixedName(flag.shortName) ~ "' already exists")
    in (findConflictingOption(flag.longName) is null,
        "Option '" ~ findConflictingOption(flag.longName).prefixedName(flag.longName) ~ "' already exists")
    in (findConflictingOption(flag.negativeName()) is null,
        "Option '" ~ findConflictingOption(flag.negativeName()).prefixedName(flag.negativeName()) ~ "' already exists") {
        flags ~= flag;
        return cast(Self) this;
    }

    /// Ditto
    public Self flag(this Self)(Flag flag) pure nothrow {
        return cast(Self) this.add(flag);
    }

    /**
     * Adds an argument.
     *
     * Precondition: The argument must not be null. This command must have no subcommands, no argument with
     * the same name, and no existing variadic argument.
     */
    public Self add(this Self)(Argument arg) pure nothrow
    in (subcommands.empty(), "Cannot add arguments to a command that has subcommands")
    in (findArgument(arg.name) is null, "Argument '" ~ arg.name ~ "' already exists")
    in (arguments.empty() || !arguments[$ - 1].variadic, "Cannot add arguments after a variadic argument") {
        arguments ~= arg;
        return cast(Self) this;
    }

    /// Ditto
    public Self argument(this Self)(Argument arg) pure nothrow {
        return cast(Self) this.add(arg);
    }

    /**
     * Adds an option or flag from formatted string. Use `--[no-]name` for a negatable flag.
     *
     * Precondition: The format and any applicable default value must satisfy the requirements of `Option.fromString`
     * or `Flag.fromString`, as appropriate. The resulting definition must satisfy the corresponding `add` preconditions.
     *
     * Params:
     *   format = Formatted string defining option or flag.
     *   description = Description of the option or flag.
     *   defaultValue = Default value for option, or `null`.
     */
    public Self option(this Self)(string format, string description, string defaultValue = null) pure nothrow {
        bool parameter = format.canFind("<");
        const bracket = format.indexOf('[');
        if (!parameter && bracket >= 0) {
            const before = format[0 .. bracket];
            size_t start;
            foreach_reverse (i; 0 .. before.length) {
                if (before[i] == ',') {
                    start = i + 1;
                    break;
                }
            }
            const negation = before[start .. $].strip() == "--" && format[bracket .. $].startsWith("[no-]");
            parameter = !negation || format[bracket + "[no-]".length .. $].canFind("[");
        }
        if (parameter)
            return cast(Self) this.add(Option.fromString(format, description, defaultValue));
        else
            return cast(Self) this.add(Flag.fromString(format, description));
    }

    /**
     * Adds an option from formatted string with a function that provides the suggestions for its value.
     *
     * Precondition: The format must satisfy the requirements of `Option.fromString`, and the resulting option
     * must satisfy the option `add` preconditions.
     *
     * Params:
     *   format = Formatted string defining the option.
     *   description = Description of the option.
     *   completer = Function receiving the typed prefix of the value and returning the suggestions.
     */
    public Self option(this Self)(
        string format,
        string description,
        string[] delegate(string prefix) @system completer,
    ) pure nothrow {
        return cast(Self) this.option(format, description, null, completer);
    }

    /**
     * Adds an option from formatted string with a default value and a function that provides the suggestions for its
     * value.
     *
     * Precondition: The format and default value must satisfy the requirements of `Option.fromString`, and the
     * resulting option must satisfy the option `add` preconditions.
     *
     * Params:
     *   format = Formatted string defining the option.
     *   description = Description of the option.
     *   defaultValue = Default value of the parameter, or `null`.
     *   completer = Function receiving the typed prefix of the value and returning the suggestions.
     */
    public Self option(this Self)(
        string format,
        string description,
        string defaultValue,
        string[] delegate(string prefix) @system completer,
    ) pure nothrow {
        return cast(Self) this.add(Option.fromString(format, description, defaultValue).completer(completer));
    }

    /**
     * Adds an option with a completion function receiving the prefix and its previously entered values.
     *
     * Precondition: The format must satisfy the requirements of `Option.fromString`, and the resulting option
     * must satisfy the option `add` preconditions.
     *
     * Params:
     *   format = Formatted string defining the option.
     *   description = Description of the option.
     *   completer = Function receiving the typed prefix and completed values of this option, regardless of spelling,
     *               excluding the current value, and returning suggestions.
     */
    public Self option(this Self)(
        string format,
        string description,
        string[] delegate(string prefix, const(string)[] previous) @system completer,
    ) pure nothrow {
        return cast(Self) this.option(format, description, null, completer);
    }

    /**
     * Adds an option with a default value and a completion function receiving the prefix and its
     * previously entered values.
     *
     * Precondition: The format and default value must satisfy the requirements of `Option.fromString`, and the
     * resulting option must satisfy the option `add` preconditions.
     *
     * Params:
     *   format = Formatted string defining the option.
     *   description = Description of the option.
     *   defaultValue = Default value of the option, or `null`.
     *   completer = Function receiving the typed prefix and completed values of this option, regardless of spelling,
     *               excluding the current value, and returning suggestions.
     */
    public Self option(this Self)(
        string format,
        string description,
        string defaultValue,
        string[] delegate(string prefix, const(string)[] previous) @system completer,
    ) pure nothrow {
        return cast(Self) this.add(Option.fromString(format, description, defaultValue).completer(completer));
    }

    /// Adds an option without a default value or completion function.
    public Self option(this Self)(string format, string description, typeof(null) defaultValue) pure nothrow {
        return cast(Self) this.option(format, description);
    }

    /// Adds an option with a default value and without a completion function.
    public Self option(this Self)(
        string format,
        string description,
        string defaultValue,
        typeof(null) completer,
    ) pure nothrow {
        return cast(Self) this.add(Option.fromString(format, description, defaultValue));
    }

    /**
     * Adds an argument from formatted string.
     *
     * Precondition: The format and default value must satisfy the requirements of `Argument.fromString`, and the
     * resulting argument must satisfy the argument `add` preconditions.
     *
     * Params:
     *   format = Formatted string defining the argument.
     *   description = Description of the argument.
     *   defaultValue = Default value of the argument, or `null`.
     */
    public Self argument(this Self)(string format, string description, string defaultValue = null) pure nothrow {
        return cast(Self) this.add(Argument.fromString(format, description, defaultValue));
    }

    /**
     * Adds an argument from formatted string with a function that provides the suggestions for its value.
     *
     * Precondition: The format must satisfy the requirements of `Argument.fromString`, and the resulting argument
     * must satisfy the argument `add` preconditions.
     *
     * Params:
     *   format = Formatted string defining the argument.
     *   description = Description of the argument.
     *   completer = Function receiving the typed prefix of the value and returning the suggestions.
     */
    public Self argument(this Self)(
        string format,
        string description,
        string[] delegate(string prefix) @system completer,
    ) pure nothrow {
        return cast(Self) this.argument(format, description, null, completer);
    }

    /**
     * Adds an argument from formatted string with a default value and a function that provides the suggestions for its
     * value.
     *
     * Precondition: The format and default value must satisfy the requirements of `Argument.fromString`, and the
     * resulting argument must satisfy the argument `add` preconditions.
     *
     * Params:
     *   format = Formatted string defining the argument.
     *   description = Description of the argument.
     *   defaultValue = Default value of the argument, or `null`.
     *   completer = Function receiving the typed prefix of the value and returning the suggestions.
     */
    public Self argument(this Self)(
        string format,
        string description,
        string defaultValue,
        string[] delegate(string prefix) @system completer,
    ) pure nothrow {
        return cast(Self) this.add(Argument.fromString(format, description, defaultValue).completer(completer));
    }

    /**
     * Adds a variadic argument with a completion function receiving the prefix and its previously entered values.
     *
     * Precondition: The format must describe a variadic argument and satisfy the requirements of
     * `Argument.fromString`. The resulting argument must satisfy the argument `add` preconditions.
     *
     * Params:
     *   format = Formatted string defining the variadic argument.
     *   description = Description of the argument.
     *   completer = Function receiving the typed prefix and completed values of this argument, excluding the current
     *               value, and returning suggestions.
     */
    public Self argument(this Self)(
        string format,
        string description,
        string[] delegate(string prefix, const(string)[] previous) @system completer,
    ) pure nothrow {
        return cast(Self) this.argument(format, description, null, completer);
    }

    /**
     * Adds a variadic argument with a default value and a completion function receiving the prefix and its
     * previously entered values.
     *
     * Precondition: The format must describe a variadic argument. The format and default value must satisfy
     * the requirements of `Argument.fromString`, and the argument must satisfy the argument `add` preconditions.
     *
     * Params:
     *   format = Formatted string defining the variadic argument.
     *   description = Description of the argument.
     *   defaultValue = Default value of the argument, or `null`.
     *   completer = Function receiving the typed prefix and completed values of this argument, excluding the current
     *               value, and returning suggestions.
     */
    public Self argument(this Self)(
        string format,
        string description,
        string defaultValue,
        string[] delegate(string prefix, const(string)[] previous) @system completer,
    ) pure nothrow {
        return cast(Self) this.add(Argument.fromString(format, description, defaultValue).completer(completer));
    }

    /// Adds an argument without a default value or completion function.
    public Self argument(this Self)(string format, string description, typeof(null) defaultValue) pure nothrow {
        return cast(Self) this.argument(format, description);
    }

    /// Adds an argument with a default value and without a completion function.
    public Self argument(this Self)(
        string format,
        string description,
        string defaultValue,
        typeof(null) completer,
    ) pure nothrow {
        return cast(Self) this.argument(format, description, defaultValue);
    }

    /**
     * Sets the action delegate to be executed for this command. The default action is to print help for the command.
     *
     * Params:
     *   action = Delegate to execute when command runs.
     */
    public Self action(this Self)(int delegate(ParsedArgs) @system action) pure nothrow @nogc {
        action_ = action;
        return cast(Self) this;
    }

    /**
     * Gets the usage string for this command.
     *
     * Precondition: The command chain must be non-empty and its first command must be a `Program`.
     *
     * Params:
     *   colors = Whether to use colors in the usage string.
     */
    public string usage(bool colors = false)() const
    in (chain !is null, "Command chain is not initialised")
    in (!chain.empty(), "Command chain is empty. The command should have at least itself in its chain.")
    in (cast(const Program) chain[0] !is null, "First command in chain must be Program") {
        auto program = cast(const Program) chain[0];

        Appender!string sb;
        sb.put(program.name());
        if ((chain.length > 1 || !subcommands.empty()) && (program.versionOption() || program.helpOption())) {
            immutable label = chain.length > 1 ? "global options" : "options";
            static if (colors)
                sb.put(" " ~ "[".brightBlack() ~ label.dim() ~ "]".brightBlack());
            else
                sb.put(" [" ~ label ~ "]");
        }
        if (chain.length > 1)
            sb.put(" " ~ chain[1..$].map!(c => c.name()).array.join(" "));
        if (!subcommands.empty()) {
            static if (colors)
                sb.put(" " ~ "<".brightBlack() ~ "command".dim() ~ ">".brightBlack() ~ " " ~ "...".brightBlack());
            else
                sb.put(" <command> ...");
        } else {
            if (!options.empty() || !flags.empty()) {
                const required = options.any!(o => o.required);
                static if (colors)
                    sb.put(" " ~ (required
                        ? "<".brightBlack() ~ "options".dim() ~ ">".brightBlack()
                        : "[".brightBlack() ~ "options".dim() ~ "]".brightBlack()));
                else
                    sb.put(required ? " <options>" : " [options]");
            }
            foreach (arg; arguments)
                sb.put(" " ~ arg.formattedName!colors());
        }
        return sb.data;
    }

    /** Prints help for the command. */
    public int printHelp() const {
        import std.range : chainRanges = chain;

        auto doc = new Document();
        doc.add("Usage:".bold(), usage!true());

        if (description_ !is null)
            doc.add("Description:".bold(), description_);

        if (!subcommands.empty()) {
            auto s = new Section("Commands:".bold());
            doc.add(s);

            foreach (cmd; subcommands.map!(c => rebindable(c)).array.sort!((a, b) {
                return a.name() < b.name();
            })) s.add(cmd.name(), cmd.description());
        }

        if (!arguments.empty()) {
            auto s = new Section("Arguments:".bold());
            doc.add(s);

            foreach (arg; arguments)
                s.add(arg.name, arg.description);
        }

        if (!flags.empty() || !options.empty()) {
            auto s = new Section("Options:".bold());
            doc.add(s);

            auto entries = chainRanges(
                flags.map!(f => Rebindable!(const Flag)(f)),
                options.map!(o => Rebindable!(const Flag)(o))
            ).array;

            foreach (opt; entries.sort!((a, b) {
                auto nameA = a.longName !is null ? a.longName : a.shortName;
                auto nameB = b.longName !is null ? b.longName : b.shortName;
                return nameA < nameB;
            })) {
                if (auto o = cast(const Option) opt.get)
                    s.add(o.formattedName!true(padded: true), opt.description);
                else
                    s.add(opt.get.formattedName!true(padded: true), opt.description);
            }
        }

        doc.print();
        return 0;
    }

    protected noreturn trustedExit(int status) const @trusted {
        exit(status);
    }

    /** Prints an error message to stderr. */
    public void error(string description) const @trusted {
        stderr.writeln("error: " ~ description);
    }

    /** Prints an error message to stderr and exits with status. */
    public noreturn error(string description, int status) const {
        error(description);
        trustedExit(status);
    }

    package ParsedArgs parse(const(string[]) args, const(Program) program) const {
        ptrdiff_t commandIndex = -1;

        if (!subcommands.empty()) {
            commandIndex = args.countUntil!(a => !a.empty() && !OptionToken.isOption(a));
            const terminator = args.countUntil("--");

            if (terminator >= 0 && (commandIndex < 0 || terminator < commandIndex))
                commandIndex = cast(size_t) terminator + 1 < args.length ? terminator + 1 : -1;
        }

        if (commandIndex >= 0) {
            const(Command) cmd = findCommand(args[commandIndex]);

            if (cmd is null) {
                const commandPath = chain.map!(c => c.name()).array.join(" ");

                const prefix = args[0..commandIndex];
                for (size_t i = 0; i < prefix.length; ++i) {
                    const arg = prefix[i];
                    if (arg == "--")
                        break;
                    if (!OptionToken.isOption(arg))
                        continue;
                    if (program.versionOption() !is null && program.versionOption().matches(arg))
                        continue;
                    if (program.helpOption() !is null && program.helpOption().matches(arg))
                        continue;

                    const token = OptionToken(arg);
                    const optName = token.name;
                    const equalsIndex = token.equalsIndex;

                    if (token.isCombined()) {
                        foreach (shortArg; token.shortNames()) {
                            if (findFlag(shortArg) is null && findOption(shortArg) is null)
                                unknownOption(shortArg, program, commandPath, false);
                        }
                        continue;
                    }

                    if (findFlag(optName) !is null)
                        continue;

                    if (findOption(optName) !is null) {
                        if (equalsIndex < 0 && i + 1 < prefix.length)
                            ++i;
                        continue;
                    }

                    unknownOption(optName, program, commandPath);
                }

                error(
                    "unknown command '" ~ args[commandIndex] ~ "'" ~ didYouMean(args[commandIndex],
                    subcommands.map!(c => c.name()).array()),
                    2
                );
            }

            return cmd.parse(args[0..commandIndex] ~ args[commandIndex + 1..$], program);
        }

        ParsedArgs parsedArgs = new ParsedArgs(this, program);
        size_t argIndex = 0;

        string[][const(Option)] parsedOptions = new string[][Option];
        string[] variadic = [];
        uint[const(Flag)] parsedFlags = new uint[Flag];
        uint[const(Flag)] negatedFlags;

        bool endOfOptions = false;

        void recordFlag(const Flag flag, string name) {
            const negative = name.startsWith("--") && flag.hasNegativeName(name[2 .. $]);
            if (negative ? (flag in parsedFlags) !is null : (flag in negatedFlags) !is null)
                error("options '--" ~ flag.longName ~ "' and '--" ~ flag.negativeName() ~ "' are mutually exclusive", 2);

            if (negative)
                negatedFlags[flag] = negatedFlags.get(flag, 0) + 1;
            else
                parsedFlags[flag] = parsedFlags.get(flag, 0) + 1;
        }

        void validate(string target, string value, const(ValueType) type) {
            if (!type.accepts(value))
                error("invalid value '" ~ value ~ "' for " ~ target ~ ": expected " ~ type.expected(), 2);
        }

        for (size_t i = 0; i < args.length; ++i) {
            string arg = args[i];

            if (!endOfOptions && arg == "--") {
                endOfOptions = true;
                continue;
            }

            if (endOfOptions || !OptionToken.isOption(arg)) {
                if (argIndex + 1 > arguments.length) {
                    if (variadic.empty())
                        error("unexpected argument '" ~ arg ~ "'", 2);

                    validate("argument '" ~ arguments[$ - 1].name ~ "'", arg, arguments[$ - 1].valueType);
                    variadic ~= arg;
                    continue;
                }

                const(Argument) argument = arguments[argIndex++];
                validate("argument '" ~ argument.name ~ "'", arg, argument.valueType);

                if (argument.variadic)
                    variadic ~= arg;
                else
                    parsedArgs.setArgument(argument, arg);

                continue;
            }

            if (program.versionOption() !is null && program.versionOption().matches(arg))
                trustedExit(program.printVersion());

            if (program.helpOption() !is null && program.helpOption().matches(arg))
                trustedExit(printHelp());

            const token = OptionToken(arg);
            const optName = token.name;
            const equalsIndex = token.equalsIndex;

            if (token.isCombined()) {
                foreach (shortArg; token.shortNames()) {
                    const(Flag) f = findFlag(shortArg);

                    if (f !is null) {
                        recordFlag(f, shortArg);
                        continue;
                    }

                    const(Option) opt = findOption(shortArg);

                    if (opt !is null)
                        error("missing value for option '" ~ shortArg ~ "'", 2);

                    unknownOption(shortArg, program, suggest: false);
                }

                if (equalsIndex >= 0)
                    error("unexpected '=' in combined short options '" ~ optName ~ "'", 2);

                continue;
            }

            const(Flag) flag = findFlag(optName);

            if (flag !is null) {
                if (equalsIndex >= 0)
                    error("unexpected '=' for option '" ~ optName ~ "'", 2);

                recordFlag(flag, optName);
                continue;
            }

            const(Option) option = findOption(optName);

            if (option is null)
                unknownOption(optName, program);

            string value;

            if (equalsIndex >= 0)
                value = arg[equalsIndex + 1..$];
            else if (i + 1 < args.length)
                value = args[++i];
            else
                error("missing value for option '" ~ optName ~ "'", 2);

            validate("option '" ~ optName ~ "'", value, option.valueType);

            if (option in parsedOptions)
                parsedOptions[option] ~= value;
            else
                parsedOptions[option] = [value];
        }

        if (!variadic.empty())
            parsedArgs.setArgumentList(variadic);

        foreach (flag, count; parsedFlags)
            parsedArgs.setFlag(flag, count);
        foreach (flag, count; negatedFlags)
            parsedArgs.setFlag(flag, count, true);

        foreach (opt, value; parsedOptions)
            parsedArgs.setOption(opt, value);

        foreach (opt; options) {
            if (parsedArgs.hasOption(opt))
                continue;

            const value = opt.environmentVariable() !is null
                ? environment.get(opt.environmentVariable(), "")
                : "";

            if (!value.empty()) {
                validate("environment variable '" ~ opt.environmentVariable() ~ "'", value, opt.valueType);
                parsedArgs.setOption(opt, [value]);
                continue;
            }

            if (opt.required)
                error("missing required option '" ~ opt.formattedName() ~ "'", 2);

            if (opt.defaultValue !is null)
                parsedArgs.setOption(opt, [opt.defaultValue]);
        }

        foreach (arg; arguments) {
            if (!arg.variadic) {
                if (parsedArgs.hasArgument(arg))
                    continue;

                if (arg.required)
                    error("missing required argument '" ~ arg.name ~ "'", 2);

                if (arg.defaultValue !is null)
                    parsedArgs.setArgument(arg, arg.defaultValue);

                continue;
            }

            if (parsedArgs.variadic !is null && !parsedArgs.variadic.empty())
                continue;

            if (arg.required)
                error("missing required argument '" ~ arg.name ~ "'", 2);

            if (arg.defaultValue !is null)
                parsedArgs.setArgumentList([arg.defaultValue]);
        }

        return parsedArgs;
    }

    public int run(const(string[]) args, const(Program) program) const @system {
        auto parsed = parse(args, program);
        return parsed.command.action_(parsed);
    }
}
