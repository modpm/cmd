module cmd.program;

import core.stdc.stdlib;
import std.array;
import std.stdio;

import cmd.argument;
import cmd.command;
import cmd.flag;
import cmd.option;
import cmd.parsed_args;

/** Represents a command-line program. */
public @safe class Program : Command {
    private string versionStr;
    private Flag versionOptionFlag;
    private Flag helpOptionFlag;

    /**
     * Constructs a new program with the given name.
     *
     * Params:
     *   name = Name of the program.
     */
    public this(string name) pure nothrow {
        super(name);
        this.chain = [this];
    }

    /** Sets the version of the program. */
    public Self versionString(this Self)(string ver) pure nothrow @nogc {
        this.versionStr = ver;
        return cast(Self) this;
    }

    /** Gets the version of the program. */
    public string versionString() const pure nothrow @nogc {
        return versionStr;
    }

    /** Sets the version flag for the program and enables getting the version with it. */
    public Self versionOption(this Self)(Flag flag) pure nothrow
    in (versionStr !is null, "Version is not set")
    in (versionOptionFlag is null, "Version option already set")
    in (!this.hasOptionNameInSubtree(flag.shortName), "Option '-" ~ flag.shortName ~ "' already exists")
    in (!this.hasOptionNameInSubtree(flag.longName), "Option '--" ~ flag.longName ~ "' already exists") {
        this.add(flag);
        versionOptionFlag = flag;
        return cast(Self) this;
    }

    /** Sets the version flag for the program from formatted string and enables getting the version with it. */
    public Self versionOption(this Self)(string format, string description) pure nothrow {
        return cast(Self) this.versionOption(Flag.fromString(format, description));
    }

    /** Gets the version flag for the program. */
    public const(Flag) versionOption() const pure nothrow @nogc {
        return versionOptionFlag;
    }

    /** Prints the version and returns 0. */
    public const(int) printVersion() const @trusted in (versionStr !is null, "Version is not set") {
        writeln(versionStr);
        return 0;
    }

    /** Sets the help flag for the program from formatted string and enables getting command help with it. */
    public Self helpOption(this Self)(string format, string description) pure nothrow {
        return cast(Self) this.helpOption(Flag.fromString(format, description));
    }


    /** Sets the help flag for the program and enables getting command help with it. */
    public Self helpOption(this Self)(Flag flag) pure nothrow
    in (helpOptionFlag is null, "Help option already set")
    in (!this.hasOptionNameInSubtree(flag.shortName), "Option '-" ~ flag.shortName ~ "' already exists")
    in (!this.hasOptionNameInSubtree(flag.longName), "Option '--" ~ flag.longName ~ "' already exists") {
        this.add(flag);
        helpOptionFlag = flag;
        return cast(Self) this;
    }

    /** Gets the help flag for the program. */
    public const(Flag) helpOption() const pure nothrow @nogc {
        return helpOptionFlag;
    }

    /**
     * Gets the parsed arguments.
     */
    public ParsedArgs parse(string[] args) const {
        return super.parse(args[1..$], this);
    }

    /**
     * Runs the program with the given arguments.
     *
     * Params:
     *   args = Command-line arguments array.
     */
    public noreturn run(string[] args) const @system {
        trustedExit(super.run(args[1..$], this));
    }
}
