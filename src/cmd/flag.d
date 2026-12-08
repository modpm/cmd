module cmd.flag;

import std.range : empty;
import std.string : indexOf, split, startsWith, strip;

import cmd.ansi : brightBlack, dim;

/**
 * Represents a command-line flag.
 */
public @safe class Flag {
    /** Single-character short name, or `null`. */
    public immutable string shortName;

    /** Long name, or `null`. */
    public immutable string longName;

    /** Whether the flag also accepts the opposing `--no-` form. */
    public immutable bool negatable;

    /** Description of the flag. */
    public immutable string description;

    /**
     * Placeholder for padding when there is no short option.
     *
     * 4 spaces as placeholder for: minus (`-`) + any letter (`a`) + comma (`,`) + space (` `)
     * Example: `-a, ` (4 characters)
     */
    public static const enum PADDING_MISSING_SHORT = "    ";

    /**
     * Constructs a flag.
     *
     * Precondition: At least one name must be provided. A non-null short name must consist of one byte,
     * and a non-null long name must be non-empty and contain no spaces. A negatable flag must have a long name.
     *
     * Params:
     *   shortName = Single-character short name, or `null`.
     *   longName = Long name, or `null`.
     *   description = Description of the flag.
     *   negatable = Whether to accept the opposing `--no-` form.
     */
    public this(string shortName, string longName, string description, bool negatable = false) pure nothrow @nogc
    in (shortName is null || shortName.length == 1, "Short name must be a single character")
    in (longName is null || !longName.empty(), "Long name must be non-empty")
    in (longName is null || longName.indexOf(' ') < 0, "Long name must not contain spaces")
    in (shortName !is null || longName !is null, "At least one of shortName or longName must be provided")
    in (!negatable || longName !is null, "A negatable flag must have a long name") {
        this.shortName = shortName;
        this.longName = longName;
        this.description = description;
        this.negatable = negatable;
    }

    /**
     * Creates a flag from a formatted string.
     *
     * Format may include short name `-x` and/or long name `--name`, comma-separated.
     * Use `--[no-]name` to accept both `--name` and `--no-name`, which are mutually exclusive.
     * Negation is not supported by value-taking options or automatic help and version flags.
     *
     * Precondition: The format must contain at most one short and one long name, with the corresponding
     * `-` and `--` prefixes. At least one name must be present, and both names must satisfy the constructor
     * preconditions.
     *
     * Params:
     *   format = Formatted string.
     *   description = Description of the flag.
     */
    public static Flag fromString(string format, string description) pure nothrow {
        auto parts = format.split(",");
        assert(parts.length <= 2, "Expected 1 or 2 parts in flag format");

        string shortOpt;
        string longOpt;
        bool negatable;

        foreach (part; parts) {
            part = part.strip();
            assert(part.startsWith("-"), "Flag must start with '-' or '--'");

            if (part.startsWith("--")) {
                assert(longOpt is null, "Multiple long names are not allowed");
                longOpt = part[2 .. $];
                if (longOpt.startsWith("[no-]")) {
                    negatable = true;
                    longOpt = longOpt["[no-]".length .. $];
                    assert(!longOpt.empty(), "Long name must be non-empty");
                }
                continue;
            }
            assert(shortOpt is null, "Multiple short names are not allowed");
            shortOpt = part[1 .. $];
        }

        return new Flag(shortOpt, longOpt, description, negatable);
    }

    /**
     * Returns the formatted option name, e.g., `-h, --help` or `-a, --[no-]adopt`.
     *
     * Params:
     *   padded = Whether to prepend padding when the short name is absent.
     */
    public string formattedName(bool padded = false) const pure nothrow {
        return formatName(negatable ? "--[no-]" : "--", padded);
    }

    /**
     * Returns the formatted flag name, optionally styling the negation marker.
     *
     * Params:
     *   colors = Whether to use colors.
     *   padded = Whether to prepend padding when the short name is absent.
     */
    public string formattedName(bool colors)(bool padded = false) const nothrow {
        static if (colors) {
            if (negatable)
                return formatName("--" ~ "[".brightBlack() ~ "no-".dim() ~ "]".brightBlack(), padded);
        }
        return formattedName(padded);
    }

    private string formatName(string longPrefix, bool padded) const pure nothrow {
        if (shortName !is null) {
            return longName !is null
                ? "-" ~ shortName ~ ", " ~ longPrefix ~ longName
                : "-" ~ shortName;
        }

        return (padded ? PADDING_MISSING_SHORT : "")
            ~ (longName !is null ? longPrefix ~ longName : "");
    }

    package(cmd) string negativeName() const pure nothrow {
        return negatable ? "no-" ~ longName : null;
    }

    package bool hasNegativeName(string name) const pure nothrow @nogc {
        return negatable && name.startsWith("no-") && name[3 .. $] == longName;
    }

    package bool hasName(string name) const pure nothrow @nogc {
        return name.length != 0 && (name == shortName || name == longName || hasNegativeName(name));
    }

    package string prefixedName(string name) const pure nothrow
    in (hasName(name)) {
        return name == shortName ? "-" ~ name : "--" ~ name;
    }

    /**
     * Checks whether the given query matches this flag, including its negative form if negatable.
     *
     * Params:
     *   query = String to check.
     */
    public bool matches(string query) const pure nothrow @nogc {
        if (query.length == 0)
            return false;

        if (query.startsWith("--"))
            return (longName !is null && longName == query[2 .. $]) || hasNegativeName(query[2 .. $]);

        if (query.startsWith("-"))
            return shortName !is null && shortName == query[1 .. $];

        return hasName(query);
    }

    public override hash_t toHash() const pure nothrow {
        return formattedName().hashOf();
    }

    public override bool opEquals(Object o) const pure nothrow {
        if (auto other = cast(Flag) o)
            return negatable == other.negatable && formattedName() == other.formattedName();
        return false;
    }
}
