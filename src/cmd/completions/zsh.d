module cmd.completions.zsh;

import std.algorithm;
import std.array;
import std.conv;
import std.range : iota;
import std.regex;
import std.string;

import cmd.command;
import cmd.flag;
import cmd.program;
import cmd.value_type;

package(cmd) final class ZshCompletion {
    package(cmd) static string generate(const(Program) program) {
        string quote(string text) {
            return "'" ~ text.replace("'", "'\\''") ~ "'";
        }

        string escape(string text) {
            return text.replace("\\", "\\\\").replace(":", "\\:").replace("[", "\\[").replace("]", "\\]");
        }

        string[] names(const(Flag) flag) {
            string[] result;
            if (flag.shortName !is null)
                result ~= "-" ~ flag.shortName;
            if (flag.longName !is null)
                result ~= "--" ~ flag.longName;
            if (flag.negatable)
                result ~= "--" ~ flag.negativeName();
            return result;
        }

        string spec(string prefix, string[] spellings, string rest) {
            return spellings.length > 1
                ? quote(prefix) ~ "{" ~ spellings.join(",") ~ "}" ~ quote(rest)
                : quote(prefix ~ spellings[0] ~ rest);
        }

        const root = "_" ~ program.name().replaceAll(regex("[^A-Za-z0-9_]"), "_");
        auto suggesters = appender!string;
        size_t suggesterCount = 0;
        bool hasVariadicCompleter;
        bool hasRepeatedCompleter;

        string action(const(ValueType) type, bool dynamic, string parameter, string context = null, bool repeated = false) {
            if (dynamic) {
                const name = root ~ "_suggest_" ~ (++suggesterCount).to!string;
                if (repeated)
                    hasRepeatedCompleter = true;
                else if (context !is null)
                    hasVariadicCompleter = true;
                suggesters.put(name ~ "() {\n    " ~ root ~ (repeated ? "_suggest_repeated "
                    : context !is null ? "_suggest_variadic " : "_suggest ")
                    ~ quote(parameter) ~ (context !is null ? " " ~ context : "") ~ "\n}\n\n");
                return name;
            }
            final switch (type.kind) {
                case ValueType.Kind.file:
                    return "_files";
                case ValueType.Kind.dir:
                    return "_files -/";
                case ValueType.Kind.choice:
                    return "(" ~ type.choices.map!(c => c.replace(" ", "\\ ")).join(" ") ~ ")";
                case ValueType.Kind.text:
                case ValueType.Kind.integer:
                    return " ";
            }
        }

        size_t counter = 0;
        auto functions = appender!string;

        string visit(const(Command) cmd, bool isRoot, string path) {
            const name = isRoot ? root : root ~ "_" ~ (++counter).to!string;

            const(Flag)[] flags;
            void addFlag(const(Flag) flag) {
                if (!flags.any!(f => names(f) == names(flag)))
                    flags ~= flag;
            }
            if (program.helpOption() !is null)
                addFlag(program.helpOption());
            if (program.versionOption() !is null)
                addFlag(program.versionOption());
            foreach (flag; cmd.flags)
                addFlag(flag);

            string[] specs;
            const positionals = cmd.subcommands.empty() ? cmd.arguments.length : 1;
            const exclusion = "(- *" ~ iota(1, positionals + 1).map!(n => " " ~ n.to!string).join() ~ ")";
            foreach (flag; flags)
                specs ~= spec(
                    program.versionOption() !is null && names(flag) == names(program.versionOption()) ? exclusion ~ "*" : "*",
                    names(flag),
                    "[" ~ escape(flag.description) ~ "]"
                );
            string[] optionNames;
            foreach (opt; cmd.options)
                optionNames ~= names(opt);
            foreach (opt; cmd.options) {
                string context;
                if (opt.hasContextCompleter()) {
                    const aliases = names(opt);
                    context = path.split().length.to!string ~ " " ~ aliases.length.to!string ~ " "
                        ~ aliases.map!(n => quote(n)).join(" ") ~ " " ~ optionNames.map!(n => quote(n)).join(" ");
                }
                specs ~= spec(
                    "*",
                    names(opt).map!(n => n ~ "=").array,
                    "[" ~ escape(opt.description) ~ "]:" ~ escape(opt.paramName) ~ ":"
                        ~ action(opt.valueType, opt.hasCompleter(), path ~ ":" ~ names(opt)[$ - 1], context,
                            opt.hasContextCompleter())
                );
            }

            string[] dispatch;
            string[] listing;
            foreach (sub; cmd.subcommands) {
                const subName = visit(sub, false, path.empty() ? sub.name() : path ~ " " ~ sub.name());
                const entry = sub.name().replace("\\", "\\\\").replace(":", "\\:");
                listing ~= quote(sub.description().empty() ? entry : entry ~ ":" ~ sub.description());
                dispatch ~= sub.name() ~ ") " ~ subName ~ " ;;";
            }

            if (!cmd.subcommands.empty()) {
                specs ~= quote("1: :->command");
                specs ~= quote("*:: :->args");
                functions.put(
                    name ~ "() {\n"
                    ~ (isRoot && hasRepeatedCompleter
                    ? "    local -a cmd_completion_words=(\"${words[@]}\")\n"
                        ~ "    local cmd_completion_current=$CURRENT\n"
                    : "")
                    ~ "    local context state state_descr line\n"
                    ~ "    typeset -A opt_args\n\n"
                    ~ "    _arguments -C -s -S -A '-?*' \\\n"
                    ~ specs.map!(s => "        " ~ s).join(" \\\n") ~ "\n\n"
                    ~ "    case $state in\n"
                    ~ "        command)\n"
                    ~ "            local -a commands=(\n"
                    ~ listing.map!(l => "                " ~ l).join("\n") ~ "\n"
                    ~ "            )\n"
                    ~ "            _describe -t commands 'command' commands\n"
                    ~ "            ;;\n"
                    ~ "        args)\n"
                    ~ "            case $line[1] in\n"
                    ~ dispatch.map!(d => "                " ~ d).join("\n") ~ "\n"
                    ~ "            esac\n"
                    ~ "            ;;\n"
                    ~ "    esac\n"
                    ~ "}\n\n"
                );
                return name;
            }

            foreach (i, arg; cmd.arguments) {
                const message = escape(arg.description.empty() ? arg.name : arg.description);
                string context;
                if (arg.hasVariadicCompleter()) {
                    string[] options;
                    foreach (opt; cmd.options)
                        options ~= names(opt);
                    context = i.to!string ~ (options.empty() ? "" : " " ~ options.map!(n => quote(n)).join(" "));
                }
                const rest = message ~ ":" ~ action(arg.valueType, arg.hasCompleter(), path ~ ":" ~ i.to!string, context);
                specs ~= quote(arg.variadic ? "*:" ~ rest : arg.required ? ":" ~ rest : "::" ~ rest);
            }
            functions.put(
                name ~ "() {\n"
                ~ (isRoot && hasRepeatedCompleter
                    ? "    local -a cmd_completion_words=(\"${words[@]}\")\n"
                        ~ "    local cmd_completion_current=$CURRENT\n"
                    : "")
                ~ (specs.empty()
                    ? "    return 1\n"
                    : "    _arguments -s -S \\\n" ~ specs.map!(s => "        " ~ s).join(" \\\n") ~ "\n")
                ~ "}\n\n"
            );
            return name;
        }

        visit(program, true, "");

        return "#compdef " ~ program.name() ~ "\n\n"
            ~ (suggesterCount > 0
                ? root ~ "_suggest() {\n"
                    ~ "    local -a values\n"
                    ~ "    values=(${(f)\"$(" ~ quote(program.name()) ~ " completion suggest -- \"$1\" \"$PREFIX\" 2>/dev/null)\"})\n"
                    ~ "    compadd -a values\n"
                    ~ "}\n\n"
                    ~ (hasVariadicCompleter
                        ? root ~ "_suggest_variadic() {\n"
                            ~ "    local parameter=$1 start=$2 i w pending=0 ended=0 npos=0\n"
                            ~ "    shift 2\n"
                            ~ "    local -a option_names=(\"$@\") previous values\n"
                            ~ "    for ((i = 2; i < CURRENT; i++)); do\n"
                            ~ "        w=${(Q)words[i]}\n"
                            ~ "        if ((pending)); then pending=0; continue; fi\n"
                            ~ "        if ((!ended)); then\n"
                            ~ "            if [[ $w == -- ]]; then ended=1; continue; fi\n"
                            ~ "            if [[ $w == -?* ]]; then\n"
                            ~ "                if (( ${option_names[(Ie)$w]} )); then pending=1; fi\n"
                            ~ "                continue\n"
                            ~ "            fi\n"
                            ~ "        fi\n"
                            ~ "        if ((npos >= start)); then previous+=(\"$w\"); fi\n"
                            ~ "        ((npos += 1))\n"
                            ~ "    done\n"
                            ~ "    values=(${(f)\"$(" ~ quote(program.name())
                            ~ " completion suggest -- \"$parameter\" \"$PREFIX\" \"${previous[@]}\" 2>/dev/null)\"})\n"
                            ~ "    compadd -a values\n"
                            ~ "}\n\n"
                        : "")
                    ~ (hasRepeatedCompleter
                        ? root ~ "_suggest_repeated() {\n"
                            ~ `    local parameter=$1 depth=$2 count=$3 i w name pending="" ended=0
    shift 3
    local -a target_names option_names previous values
    for ((i = 0; i < count; i++)); do
        target_names+=("$1")
        shift
    done
    option_names=("$@")
    for ((i = 2; i < cmd_completion_current; i++)); do
        w=${(Q)cmd_completion_words[i]}
        if [[ -n $pending ]]; then
            if (( ${target_names[(Ie)$pending]} )); then previous+=("$w"); fi
            pending=""
            continue
        fi
        if ((!ended)); then
            if [[ $w == -- ]]; then ended=1; continue; fi
            if [[ $w == -*=* ]]; then
                name=${w%%=*}
                if (( ${target_names[(Ie)$name]} )); then previous+=("${w#*=}"); fi
                continue
            fi
            if [[ $w == -?* ]]; then
                if ((depth == 0 && ${option_names[(Ie)$w]})); then pending=$w; fi
                continue
            fi
        fi
        if ((depth > 0)); then ((depth -= 1)); fi
    done
`
                            ~ "    values=(${(f)\"$(" ~ quote(program.name())
                            ~ " completion suggest -- \"$parameter\" \"$PREFIX\" \"${previous[@]}\" 2>/dev/null)\"})\n"
                            ~ "    compadd -a values\n"
                            ~ "}\n\n"
                        : "")
                    ~ suggesters.data
                : "")
            ~ functions.data
            ~ "if [[ ${funcstack[1]} == " ~ root ~ " ]]; then\n"
            ~ "    " ~ root ~ " \"$@\"\n"
            ~ "else\n"
            ~ "    compdef " ~ root ~ " " ~ quote(program.name()) ~ "\n"
            ~ "fi\n";
    }
}
