module cmd.argument;

import std.string;

import cmd.ansi;
import cmd.value_type;

/** Represents a command-line argument. */
public @safe class Argument {
    /** Name of the argument. */
    public immutable string name;

    /** Description of the argument. */
    public immutable string description;

    /** Whether the argument is required. */
    public immutable bool required;

    /** Whether the argument accepts multiple values. */
    public immutable bool variadic;

    /** Default value of the argument, or `null`. */
    public immutable string defaultValue;

    /** Type of the argument value. */
    public immutable ValueType valueType;

    private string[] delegate(string) @system completer_;
    private string[] delegate(string, const(string)[]) @system variadicCompleter;

    /**
     * Constructs an argument.
     *
     * Precondition: The name must be non-empty. A required argument cannot have a default value, and any
     * default value must be accepted by the value type.
     *
     * Params:
     *   name = Name of the argument.
     *   required = Whether the argument is required.
     *   variadic = Whether the argument accepts multiple values.
     *   description = Description of the argument.
     *   defaultValue = Default value, or `null`.
     *   valueType = Type of the argument value.
     */
    public this(
        string name,
        bool required,
        bool variadic,
        string description,
        string defaultValue = null,
        ValueType valueType = ValueType.init,
    ) pure nothrow @nogc
    in (!required || defaultValue is null, "Required argument cannot have a default value")
    in (defaultValue is null || valueType.accepts(defaultValue), "Default value does not match the value type")
    in (!name.empty(), "Argument name must be non-empty") {
        this.name = name;
        this.required = required;
        this.variadic = variadic;
        this.description = description;
        this.defaultValue = defaultValue;
        this.valueType = valueType;
    }

    /**
     * Creates an argument from a formatted string.
     *
     * Format must be enclosed in `<>` (required) or `[]` (optional). Name may be followed by `:` and a value type, e.g.,
     * "<count:int>" or "<format:json|yaml>", and may end with `...` to indicate variadic argument, e.g.,
     * "<files:file...>".
     *
     * Precondition: The format must follow the syntax above, any specified value type must be valid, and the
     * resulting name and default value must satisfy the constructor preconditions.
     *
     * Params:
     *   format = Formatted string.
     *   description = Description of the argument.
     *   defaultValue = Default value, or `null`.
     */
    public static Argument fromString(string format, string description, string defaultValue = null) pure nothrow {
        assert(
            (format.startsWith("<") && format.endsWith(">"))
            || (format.startsWith("[") && format.endsWith("]")),
            "Argument format must be enclosed in <> or []"
        );

        const isRequired = format.startsWith("<");
        const namePart = format[1..$ - 1].strip();
        const isVariadic = namePart.endsWith("...");
        const spec = isVariadic ? namePart[0..$ - 3].strip() : namePart;
        const separator = spec.indexOf(':');

        return new Argument(
            separator < 0 ? spec : spec[0..separator].strip(),
            isRequired,
            isVariadic,
            description,
            defaultValue,
            separator < 0 ? ValueType.init : ValueType.fromString(spec[separator + 1..$].strip())
        );
    }

    /**
     * Sets the function that provides the suggestions for the argument value in shell completion.
     *
     * Params:
     *   source = Function receiving the typed prefix of the value and returning the suggestions. The shell filters
     *            them by the prefix, so returning more than the matching ones is fine.
     */
    public Argument completer(string[] delegate(string prefix) @system source) pure nothrow @nogc {
        completer_ = source;
        variadicCompleter = null;
        return this;
    }

    /**
     * Sets a completion function for a variadic argument, with access to its previously entered values.
     *
     * Precondition: The argument must be variadic.
     *
     * Params:
     *   source = Function receiving the typed prefix and the completed values of this argument, in order,
     *            excluding the current value, other arguments, flags and options. The shell filters the suggestions
     *            by the prefix.
     */
    public Argument completer(string[] delegate(string prefix, const(string)[] previous) @system source) pure nothrow @nogc
    in (variadic, "Context-aware completion requires a variadic argument") {
        completer_ = null;
        variadicCompleter = source;
        return this;
    }

    /// Removes the completion function.
    public Argument completer(typeof(null) source) pure nothrow @nogc {
        completer_ = null;
        variadicCompleter = null;
        return this;
    }

    package(cmd) bool hasCompleter() const pure nothrow @nogc {
        return completer_ !is null || variadicCompleter !is null;
    }

    package(cmd) bool hasVariadicCompleter() const pure nothrow @nogc {
        return variadicCompleter !is null;
    }

    package(cmd) string[] complete(string prefix, const(string)[] previous = null) const @system in (hasCompleter()) {
        return hasVariadicCompleter() ? variadicCompleter(prefix, previous) : completer_(prefix);
    }

    /**
     * Returns formatted name, e.g., "<file>" or "[files...]".
     *
     * Params:
     *   colors = Whether to use colors.
     */
    public string formattedName(bool colors = false)() const nothrow {
        immutable namePart = valueType.label!colors(name) ~ (variadic ? (colors ? "...".dim() : "...") : "");

        static if (colors)
            return required
                ? "<".brightBlack() ~ namePart ~ ">".brightBlack()
                : "[".brightBlack() ~ namePart ~ "]".brightBlack();
        else
            return required ? "<" ~ namePart ~ ">" : "[" ~ namePart ~ "]";
    }
}
