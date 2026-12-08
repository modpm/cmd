module cmd.option;

import std.algorithm.searching : countUntil;
import std.string : endsWith, indexOf, startsWith, strip;
import std.utf : byCodeUnit;

import cmd.ansi;
import cmd.flag;
import cmd.value_type;

/** Represents a command-line option with a parameter. */
public final @safe class Option : Flag {
    /** Name of the parameter. */
    public immutable string paramName;

    /** Type of the parameter value. */
    public immutable ValueType valueType;

    /** Whether the option is required. */
    public immutable bool required;

    /** Default value of the parameter, or `null`. */
    public immutable string defaultValue;

    private string environmentVariableName;

    private string[] delegate(string) @system completer_;
    private string[] delegate(string, const(string)[]) @system contextCompleter;

    /**
     * Constructs an option.
     *
     * Precondition: The short and long names must satisfy the `Flag` constructor preconditions. The parameter
     * name must be non-empty and contain no spaces. A required option cannot have a default value, and any default
     * value must be accepted by the value type.
     *
     * Params:
     *   shortName = Single-character short name, or `null`.
     *   longName = Long name, or `null`.
     *   paramName = Name of the parameter.
     *   description = Description of the option.
     *   required = Whether the option is required.
     *   defaultValue = Default value of the parameter, or `null`.
     *   valueType = Type of the parameter value.
     */
    public this(
        string shortName,
        string longName,
        string paramName,
        string description,
        bool required,
        string defaultValue = null,
        ValueType valueType = ValueType.init,
    ) pure nothrow @nogc
    in (!required || defaultValue is null, "Required option cannot have a default value")
    in (defaultValue is null || valueType.accepts(defaultValue), "Default value does not match the value type")
    in (paramName.length > 0, "Parameter name must be non-empty")
    in (paramName.indexOf(' ') < 0, "Parameter name must not contain spaces") {
        super(shortName, longName, description);
        this.paramName = paramName;
        this.required = required;
        this.defaultValue = defaultValue;
        this.valueType = valueType;
    }

    /**
     * Creates an option from a formatted string.
     *
     * Format may include short name `-x` and/or long name `--name`, followed by parameter in `<>` (required) or `[]`
     * (optional). Example: "-o, --output <file>". The parameter name may be followed by `:` and a value type, e.g.,
     * "-p, --port <port:int>" or "--format <format:json|yaml>". Negation syntax is not supported.
     *
     * Precondition: The names must satisfy the requirements of `Flag.fromString` (without negation syntax) and be
     * separated from the enclosed parameter by a space. Any specified value type must be valid, and the resulting
     * parameter name and default value must satisfy the constructor preconditions.
     *
     * Params:
     *   format = Formatted string.
     *   description = Description of the option.
     *   defaultValue = Default value of the parameter, or `null`.
     */
    public static Option fromString(string format, string description, string defaultValue = null) pure nothrow {
        immutable text = format.strip();
        immutable start = text.byCodeUnit.countUntil!(c => c == '<' || c == '[');
        assert(start > 0, "Option format must have a short or long name before the parameter");
        assert(text[start - 1] == ' ', "Option names and parameter must be separated by a space");

        immutable names = Flag.fromString(text[0 .. start].strip(), description);
        immutable paramPart = text[start .. $];

        assert(
            (paramPart.startsWith("<") && paramPart.endsWith(">"))
            || (paramPart.startsWith("[") && paramPart.endsWith("]")),
            "Parameter part must be enclosed in '<>' or '[]'"
        );

        immutable param = paramPart[1 .. $ - 1].strip();
        immutable separator = param.indexOf(':');
        immutable name = separator < 0 ? param : param[0 .. separator].strip();

        return new Option(
            names.shortName,
            names.longName,
            name,
            description,
            paramPart.startsWith("<"),
            defaultValue,
            separator < 0 ? ValueType.init : ValueType.fromString(param[separator + 1 .. $].strip())
        );
    }

    /**
     * Sets the function that provides the suggestions for the parameter value in shell completion.
     *
     * Params:
     *   source = Function receiving the typed prefix of the value and returning the suggestions. The shell filters
     *            them by the prefix, so returning more than the matching ones is fine.
     */
    public Option completer(string[] delegate(string prefix) @system source) pure nothrow @nogc {
        completer_ = source;
        contextCompleter = null;
        return this;
    }

    /**
     * Sets a completion function receiving the previously entered values of this option.
     *
     * Params:
     *   source = Function receiving the typed prefix and completed values of this option, in order,
     *            regardless of the short or long name used. Defaults and environment fallbacks are excluded.
     *            The shell filters the suggestions by the prefix.
     */
    public Option completer(string[] delegate(string prefix, const(string)[] previous) @system source) pure nothrow @nogc {
        completer_ = null;
        contextCompleter = source;
        return this;
    }

    /// Removes the completion function.
    public Option completer(typeof(null) source) pure nothrow @nogc {
        completer_ = null;
        contextCompleter = null;
        return this;
    }

    /**
     * Sets the environment variable that provides the value if the option is not given. An empty variable counts as
     * not set.
     *
     * Params:
     *   name = Name of the environment variable.
     */
    public Option env(string name) pure nothrow @nogc {
        environmentVariableName = name;
        return this;
    }

    package string environmentVariable() const pure nothrow @nogc {
        return environmentVariableName;
    }

    package(cmd) bool hasCompleter() const pure nothrow @nogc {
        return completer_ !is null || contextCompleter !is null;
    }

    package(cmd) bool hasContextCompleter() const pure nothrow @nogc {
        return contextCompleter !is null;
    }

    package(cmd) string[] complete(string prefix, const(string)[] previous = null) const @system in (hasCompleter()) {
        return hasContextCompleter() ? contextCompleter(prefix, previous) : completer_(prefix);
    }

    /**
     * Returns formatted name with parameter placeholder, e.g., `-f, --foo <val>`.
     *
     * Params:
     *   colors = Whether to use colors.
     *   padded = Whether to add spaces at the start if there is no short option.
     */
    public string formattedName(bool colors)(bool padded = false) const nothrow {
        immutable label = valueType.label!colors(paramName);
        immutable name = super.formattedName(padded) ~ " ";

        static if (colors)
            return name ~ (required
                ? "<".brightBlack() ~ label ~ ">".brightBlack()
                : "[".brightBlack() ~ label ~ "]".brightBlack());
        else
            return name ~ (required ? "<" ~ label ~ ">" : "[" ~ label ~ "]");
    }

    /**
     * Returns formatted name with parameter placeholder, e.g., `-f, --foo <val>`.
     *
     * Params:
     *   padded = Whether to add spaces at the start if there is no short option.
     */
    public override string formattedName(bool padded = false) const pure nothrow {
        return formattedName!false(padded: padded);
    }
}
