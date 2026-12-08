module cmd.completions.nu;

import std.algorithm;
import std.array;
import std.conv;
import std.regex;
import std.string;

import cmd.command;
import cmd.flag;
import cmd.option;
import cmd.program;
import cmd.value_type;

package(cmd) final class NuCompletion {
    package(cmd) static string generate(const(Program) program) {
        string quote(string text) {
            return "\"" ~ text.replace("\\", "\\\\").replace("\"", "\\\"") ~ "\"";
        }

        string line(string text) {
            return text.replace("\r", "").replace("\n", " ");
        }

        string label(string text) {
            return text.replaceAll(regex("[^A-Za-z0-9_]"), "_");
        }

        auto completers = appender!string;
        auto externs = appender!string;

        bool hasContextCompleter;

        string type(
            string owner,
            string param,
            const(ValueType) valueType,
            bool dynamic,
            string parameter,
            const(Command) command = null,
            size_t index = 0,
            const(Option) repeated = null,
        ) {
            if (dynamic) {
                const name = "nu-complete " ~ owner ~ " " ~ param;
                if (command !is null) {
                    hasContextCompleter = true;
                    string[] options;
                    foreach (opt; command.options) {
                        if (opt.shortName !is null)
                            options ~= "-" ~ opt.shortName;
                        if (opt.longName !is null)
                            options ~= "--" ~ opt.longName;
                    }
                    if (repeated !is null) {
                        string[] aliases;
                        if (repeated.shortName !is null)
                            aliases ~= "-" ~ repeated.shortName;
                        if (repeated.longName !is null)
                            aliases ~= "--" ~ repeated.longName;
                        completers.put(
                            "    def " ~ quote(name) ~ " [place: record, token: record] {\n"
                            ~ "        let options = [" ~ options.map!(n => quote(n)).join(" ") ~ "]\n"
                            ~ "        let aliases = [" ~ aliases.map!(n => quote(n)).join(" ") ~ "]\n"
                            ~ `        let prefix = (cmd-completion-word $token.text)
        mut previous = []
        mut pending = ""
        for raw in ($place.command | skip 1 | drop 1) {
            let word = (cmd-completion-word $raw)
            if $pending != "" {
                if $pending in $aliases { $previous = ($previous | append $word) }
                $pending = ""
                continue
            }
            if $word == "--" { break }
            if ($word != "-") and ($word | str starts-with "-") {
                let pair = ($word | split row --number 2 "=")
                if ($pair | length) == 2 {
                    if $pair.0 in $aliases {
                        let value = if ($raw | str starts-with "-") { cmd-completion-word $pair.1 } else { $pair.1 }
                        $previous = ($previous | append $value)
                    }
                } else if $word in $options { $pending = $word }
            }
        }
`
                            ~ "        try { run-external " ~ quote(program.name()) ~ " \"completion\" \"suggest\" \"--\" " ~ quote(parameter)
                            ~ " $prefix ...$previous | lines } catch { [] }\n"
                            ~ "    }\n\n"
                        );
                    } else {
                        completers.put(
                            "    def " ~ quote(name) ~ " [place: record, token: record] {\n"
                            ~ "        let prefix = (cmd-completion-word $token.text)\n"
                            ~ "        let options = [" ~ options.map!(n => quote(n)).join(" ") ~ "]\n"
                            ~ "        mut positionals = []\n"
                            ~ "        mut pending = false\n"
                            ~ "        mut ended = false\n"
                            ~ "        for raw in ($place.command | skip 1 | drop 1) {\n"
                            ~ "            if $pending { $pending = false; continue }\n"
                            ~ "            let word = (cmd-completion-word $raw)\n"
                            ~ "            if not $ended {\n"
                            ~ "                if $word == \"--\" { $ended = true; continue }\n"
                            ~ "                if ($word != \"-\") and ($word | str starts-with \"-\") {\n"
                            ~ "                    if $word in $options { $pending = true }\n"
                            ~ "                    continue\n"
                            ~ "                }\n"
                            ~ "            }\n"
                            ~ "            $positionals = ($positionals | append $word)\n"
                            ~ "        }\n"
                            ~ "        let previous = ($positionals | skip " ~ index.to!string ~ ")\n"
                            ~ "        try { run-external " ~ quote(program.name()) ~ " \"completion\" \"suggest\" \"--\" " ~ quote(parameter)
                            ~ " $prefix ...$previous | lines } catch { [] }\n"
                            ~ "    }\n\n"
                        );
                    }
                } else {
                    completers.put(
                        "    def " ~ quote(name) ~ " [context: string] {\n"
                        ~ "        let prefix = ($context | split row \" \" | last)\n"
                        ~ "        try { run-external " ~ quote(program.name()) ~ " \"completion\" \"suggest\" \"--\" " ~ quote(parameter)
                        ~ " $prefix | lines } catch { [] }\n"
                        ~ "    }\n\n"
                    );
                }
                final switch (valueType.kind) {
                    case ValueType.Kind.file:
                        return "path@" ~ quote(name);
                    case ValueType.Kind.dir:
                        return "directory@" ~ quote(name);
                    case ValueType.Kind.integer:
                        return "int@" ~ quote(name);
                    case ValueType.Kind.choice:
                    case ValueType.Kind.text:
                        return "string@" ~ quote(name);
                }
            }
            final switch (valueType.kind) {
                case ValueType.Kind.file:
                    return "path";
                case ValueType.Kind.dir:
                    return "directory";
                case ValueType.Kind.choice:
                    const name = "nu-complete " ~ owner ~ " " ~ param;
                    completers.put(
                        "    def " ~ quote(name) ~ " [] {\n"
                        ~ "        [" ~ valueType.choices.map!(c => quote(c)).join(" ") ~ "]\n"
                        ~ "    }\n\n"
                    );
                    return "string@" ~ quote(name);
                case ValueType.Kind.integer:
                    return "int";
                case ValueType.Kind.text:
                    return "string";
            }
        }

        string flagSpec(const(Flag) flag) {
            if (flag.longName is null)
                return "-" ~ flag.shortName;
            return "--" ~ flag.longName ~ (flag.shortName is null ? "" : "(-" ~ flag.shortName ~ ")");
        }

        void visit(const(Command) cmd, string path) {
            string[] params;
            bool[string] seen;

            void add(const(Flag) flag, string valueType) {
                const key = flag.longName !is null ? flag.longName : flag.shortName;
                if (key in seen)
                    return;
                seen[key] = true;
                const description = flag.description.empty() ? "" : " # " ~ line(flag.description);
                params ~= "        " ~ flagSpec(flag) ~ (valueType is null ? "" : ": " ~ valueType) ~ description;
                if (flag.negatable) {
                    const negativeName = flag.negativeName();
                    seen[negativeName] = true;
                    params ~= "        --" ~ negativeName ~ description;
                }
            }

            const relative = path[program.name().length..$].strip();

            if (program.helpOption() !is null)
                add(program.helpOption(), null);
            if (program.versionOption() !is null)
                add(program.versionOption(), null);
            foreach (flag; cmd.flags)
                add(flag, null);
            foreach (opt; cmd.options)
                add(opt, type(
                    path,
                    opt.longName !is null ? opt.longName : opt.shortName,
                    opt.valueType,
                    opt.hasCompleter(),
                    relative ~ ":" ~ (opt.longName !is null ? "--" ~ opt.longName : "-" ~ opt.shortName),
                    opt.hasContextCompleter() ? cmd : null, 0, opt.hasContextCompleter() ? opt : null
                ));

            foreach (i, arg; cmd.arguments) {
                const name = label(arg.name);
                const valueType = type(path, name, arg.valueType, arg.hasCompleter(), relative ~ ":" ~ i.to!string,
                    arg.hasVariadicCompleter() ? cmd : null, i);
                params ~= "        "
                    ~ (arg.variadic ? "..." ~ name ~ ": " : arg.required ? name ~ ": " : name ~ "?: ")
                    ~ valueType
                    ~ (arg.description.empty() ? "" : " # " ~ line(arg.description));
            }

            if (!cmd.description().empty())
                externs.put("    # " ~ line(cmd.description()) ~ "\n");
            externs.put("    export extern " ~ quote(path) ~ " [\n" ~ params.join("\n") ~ "\n    ]\n\n");

            foreach (sub; cmd.subcommands)
                visit(sub, path ~ " " ~ sub.name());
        }

        visit(program, program.name());

        const module_ = "completions-" ~ label(program.name());
        return "# nushell completion for " ~ program.name() ~ "\n\n"
            ~ "module " ~ module_ ~ " {\n"
            ~ (hasContextCompleter ? `    def cmd-completion-word [word: string] {
        if ($word | str starts-with '"') or ($word | str starts-with "'") or ($word | str starts-with '` ~ "`" ~ `') {
            try { $word | from nuon | into string } catch { $word | str substring 1.. }
        } else {
            $word
        }
    }

` : "")
            ~ completers.data
            ~ externs.data.stripRight() ~ "\n"
            ~ "}\n\n"
            ~ "use " ~ module_ ~ " *\n";
    }
}
