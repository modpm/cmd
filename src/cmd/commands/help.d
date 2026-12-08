module cmd.commands.help;

import std.string : startsWith;
import std.typecons : Rebindable;

import cmd.command;
import cmd.program;

/**
 * Command to display help for commands.
 */
public @safe class HelpCommand : Command {
    /**
     * Constructs a new HelpCommand instance.
     *
     * Params:
     *   description = Command description.
     */
    public this(string description = "Show help for command") pure nothrow {
        super("help")
            .description(description)
            .argument("[command...]", "Command to show help for", (prefix, previous) {
                string[] suggestions;
                if (chain.length == 0)
                    return suggestions;

                auto target = Rebindable!(const Command)(cast(const Program) chain[0]);
                if (target.get is null)
                    return suggestions;

                foreach (cmd; previous) {
                    target = target.findCommand(cmd);
                    if (target.get is null)
                        return suggestions;
                }

                foreach (cmd; target.subcommands)
                    if (cmd.name().startsWith(prefix))
                        suggestions ~= cmd.name();
                return suggestions;
            })
            .action((args) @system {
                if (!args.hasArgument("command"))
                    return args.program.printHelp();

                Command target = cast(Command) args.program;
                foreach (cmd; args.argumentList("command")) {
                    target = cast(Command) target.findCommand(cmd);
                    if (target is null)
                        error("unknown command: " ~ cmd, 2);
                }
                return target.printHelp();
            });
    }
}
