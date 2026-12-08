module cmd.flag;

import std.range : empty;
import std.string : indexOf, split, startsWith, strip;

/**
 * Represents a command-line flag.
 */
public @safe class Flag {
    /** Single-character short name, or `null`. */
    public immutable string shortName;

    /** Long name, or `null`. */
    public immutable string longName;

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
     * Params:
     *   shortName = Single-character short name, or `null`.
     *   longName = Long name, or `null`.
     *   description = Description of the flag.
     */
    public this(string shortName, string longName, string description) pure nothrow @nogc
    in (shortName is null || shortName.length == 1, "Short name must be a single character")
    in (longName is null || !longName.empty(), "Long name must be non-empty")
    in (longName is null || longName.indexOf(' ') < 0, "Long name must not contain spaces")
    in (shortName !is null || longName !is null, "At least one of shortName or longName must be provided") {
        this.shortName = shortName;
        this.longName = longName;
        this.description = description;
    }

    /**
     * Creates a flag from a formatted string.
     *
     * Format may include short name `-x` and/or long name `--name`, comma-separated.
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

        foreach (part; parts) {
            part = part.strip();
            assert(part.startsWith("-"), "Flag must start with '-' or '--'");

            if (part.startsWith("--")) {
                assert(longOpt is null, "Multiple long names are not allowed");
                longOpt = part[2 .. $];
                continue;
            }
            assert(shortOpt is null, "Multiple short names are not allowed");
            shortOpt = part[1 .. $];
        }

        return new Flag(shortOpt, longOpt, description);
    }

    /**
     * Returns the formatted option name, e.g., `-h, --help`.
     *
     * Params:
     *   padded = Whether to prepend padding when the short name is absent.
     */
    public string formattedName(bool padded = false) const pure nothrow {
        if (shortName !is null) {
            return longName !is null
                ? "-" ~ shortName ~ ", --" ~ longName
                : "-" ~ shortName;
        }

        return (padded ? PADDING_MISSING_SHORT : "")
            ~ (longName !is null ? "--" ~ longName : "");
    }

    /** Checks whether the given raw declaration name is used by this flag. */
    package bool hasName(string name) const pure nothrow @nogc {
        return name.length != 0 && (name == shortName || name == longName);
    }

    /** Returns the declared spelling corresponding to a raw name. */
    package string prefixedName(string name) const pure nothrow
    in (hasName(name)) {
        return name == shortName ? "-" ~ name : "--" ~ name;
    }

    /**
     * Checks whether the given query matches this flag.
     *
     * Params:
     *   query = String to check.
     */
    public bool matches(string query) const pure nothrow @nogc {
        if (query.length == 0)
            return false;

        if (query.startsWith("--"))
            return longName !is null && longName == query[2 .. $];

        if (query.startsWith("-"))
            return shortName !is null && shortName == query[1 .. $];

        return hasName(query);
    }

    public override hash_t toHash() const pure nothrow {
        return formattedName().hashOf();
    }

    public override bool opEquals(Object o) const pure nothrow {
        if (auto other = cast(Flag) o)
            return formattedName() == other.formattedName();
        return false;
    }
}
