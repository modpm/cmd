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
    private string version_;
    private Flag versionOption_;
    private Flag helpOption_;

    /**
     * Constructs a new program with the given name.
     *
     * Params:
     *   name = Name of the program.
     */
    public this(string name) pure nothrow {
        super(name);
        chain = [this];
    }

    /** Sets the version of the program. */
    public Self versionString(this Self)(string ver) pure nothrow @nogc {
        version_ = ver;
        return cast(Self) this;
    }

    /** Gets the version of the program. */
    public string versionString() const pure nothrow @nogc {
        return version_;
    }

    /** Sets the version flag for the program and enables getting the version with it. */
    public Self versionOption(this Self)(Flag flag) pure nothrow
    in (version_ !is null, "Version is not set")
    in (versionOption_ is null, "Version option already set")
    in (!flag.negatable, "Version option cannot be negatable")
    in (findDeclaredOptionInSubtree(flag.shortName) is null,
        "Option '" ~ findDeclaredOptionInSubtree(flag.shortName).prefixedName(flag.shortName) ~ "' already exists")
    in (findDeclaredOptionInSubtree(flag.longName) is null,
        "Option '" ~ findDeclaredOptionInSubtree(flag.longName).prefixedName(flag.longName) ~ "' already exists") {
        this.add(flag);
        versionOption_ = flag;
        return cast(Self) this;
    }

    /** Sets the version flag for the program from formatted string and enables getting the version with it. */
    public Self versionOption(this Self)(string format, string description) pure nothrow {
        return cast(Self) this.versionOption(Flag.fromString(format, description));
    }

    /** Gets the version flag for the program. */
    public const(Flag) versionOption() const pure nothrow @nogc {
        return versionOption_;
    }

    /** Prints the version and returns 0. */
    public const(int) printVersion() const in (version_ !is null, "Version is not set") {
        writeln(version_);
        return 0;
    }

    /** Sets the help flag for the program from formatted string and enables getting command help with it. */
    public Self helpOption(this Self)(string format, string description) pure nothrow {
        return cast(Self) this.helpOption(Flag.fromString(format, description));
    }

    /** Sets the help flag for the program and enables getting command help with it. */
    public Self helpOption(this Self)(Flag flag) pure nothrow
    in (helpOption_ is null, "Help option already set")
    in (!flag.negatable, "Help option cannot be negatable")
    in (findDeclaredOptionInSubtree(flag.shortName) is null,
        "Option '" ~ findDeclaredOptionInSubtree(flag.shortName).prefixedName(flag.shortName) ~ "' already exists")
    in (findDeclaredOptionInSubtree(flag.longName) is null,
        "Option '" ~ findDeclaredOptionInSubtree(flag.longName).prefixedName(flag.longName) ~ "' already exists") {
        this.add(flag);
        helpOption_ = flag;
        return cast(Self) this;
    }

    /** Gets the help flag for the program. */
    public const(Flag) helpOption() const pure nothrow @nogc {
        return helpOption_;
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
