module cmd.completions.bash;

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

package(cmd) final class BashCompletion {
    package(cmd) static string generate(const(Program) program) {
        string quote(string text) {
            return "'" ~ text.replace("'", "'\\''") ~ "'";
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

        string assignment(const(ValueType) type, bool dynamic, string parameter) {
            if (dynamic)
                return "kind=dynamic; parameter=" ~ quote(parameter);
            final switch (type.kind) {
                case ValueType.Kind.file:
                    return "kind=file";
                case ValueType.Kind.dir:
                    return "kind=dir";
                case ValueType.Kind.choice:
                    return "kind=words; values=" ~ quote(type.choices.join(" "));
                case ValueType.Kind.text:
                case ValueType.Kind.integer:
                    return null;
            }
        }

        string[] globalFlags;
        if (program.helpOption() !is null)
            globalFlags ~= names(program.helpOption());
        if (program.versionOption() !is null)
            globalFlags ~= names(program.versionOption());

        const versionNames = program.versionOption() !is null ? names(program.versionOption()).join(" ") : "";

        auto load = appender!string;
        auto option = appender!string;
        auto argument = appender!string;

        void visit(const(Command) cmd, string path) {
            string[] flagNames = globalFlags.dup;
            foreach (flag; cmd.flags)
                foreach (name; names(flag))
                    if (!flagNames.canFind(name))
                        flagNames ~= name;
            string[] optionNames;
            foreach (opt; cmd.options)
                optionNames ~= names(opt);

            load.put(
                "        " ~ quote(path) ~ ")\n"
                ~ "            subs=" ~ quote(cmd.subcommands.map!(c => c.name()).join(" ")) ~ "\n"
                ~ "            flags=" ~ quote(flagNames.join(" ")) ~ "\n"
                ~ "            opts=" ~ quote(optionNames.join(" ")) ~ "\n"
                ~ "            ;;\n"
            );

            foreach (opt; cmd.options) {
                const parameter = path ~ ":" ~ names(opt)[$ - 1];
                const assign = opt.hasContextCompleter()
                    ? "kind=repeated; parameter=" ~ quote(parameter) ~ "; aliases=" ~ quote(names(opt).join(" "))
                    : assignment(opt.valueType, opt.hasCompleter(), parameter);
                if (assign !is null)
                    option.put(
                        "        " ~ names(opt).map!(n => quote(path ~ ":" ~ n)).join("|") ~ ") " ~ assign ~ " ;;\n"
                    );
            }

            string argumentAssignment(size_t i) {
                const arg = cmd.arguments[i];
                const parameter = path ~ ":" ~ i.to!string;
                if (arg.hasVariadicCompleter())
                    return "kind=variadic; parameter=" ~ quote(parameter) ~ "; start=" ~ i.to!string;
                return assignment(arg.valueType, arg.hasCompleter(), parameter);
            }
            if (cmd.arguments.length.iota.any!(i => argumentAssignment(i) !is null)) {
                argument.put("        " ~ quote(path) ~ ")\n            case \"$2\" in\n");
                foreach (i, arg; cmd.arguments) {
                    const pattern = arg.variadic && i + 1 == cmd.arguments.length ? "*" : i.to!string;
                    const assign = argumentAssignment(i);
                    argument.put("                " ~ pattern ~ ") " ~ (assign is null ? "" : assign ~ " ") ~ ";;\n");
                }
                argument.put("            esac\n            ;;\n");
            }

            foreach (sub; cmd.subcommands)
                visit(sub, path.empty() ? sub.name() : path ~ " " ~ sub.name());
        }

        visit(program, "");

        return `# bash completion for @PROGRAM@

@FN@_load() {
    case "$1" in
@LOAD@
    esac
}

@FN@_option() {
    case "$1" in
@OPTION@
    esac
}

@FN@_argument() {
    case "$1" in
@ARGUMENT@
    esac
}

@FN@_unquote() {
    local text=$1 quote="" c next i
    REPLY=""
    for ((i = 0; i < ${#text}; i++)); do
        c=${text:i:1}
        if [[ $quote == "'" ]]; then
            if [[ $c == "'" ]]; then quote=""; else REPLY+=$c; fi
        elif [[ $c == \\ ]]; then
            next=${text:i+1:1}
            if [[ -z $next ]]; then
                REPLY+=$c
            elif [[ -z $quote || $next == '"' || $next == \\ || $next == '$' || $next == $'\n' || $next == $'\x60' ]]; then
                ((i += 1))
                [[ $next == $'\n' ]] || REPLY+=$next
            else
                REPLY+=$c
            fi
        elif [[ $c == '"' ]]; then
            if [[ $quote == '"' ]]; then quote=""; else quote='"'; fi
        elif [[ $c == "'" && -z $quote ]]; then
            quote="'"
        else
            REPLY+=$c
        fi
    done
}

@FN@() {
    local cur cword cmd="" end=0 pending="" opt="" npos=0 eq=0 split=0 i last w prefix pre=""
    local subs flags opts kind values parameter start aliases REPLY
    local rest=$COMP_LINE trimmed normalized=1 fragment stem
    local -a words=() positionals=() option_names=() option_values=() previous=()

    COMPREPLY=()
    for ((i = 0; i <= COMP_CWORD; i++)); do
        w=${COMP_WORDS[i]}
        last=$((${#words[@]} - 1))
        trimmed=${rest#"${rest%%[![:space:]]*}"}
        if [[ $trimmed != "$w"* ]]; then
            normalized=0
            break
        fi
        if [[ $rest == "$trimmed" && $last -ge 0 ]]; then
            words[last]+=$w
            split=1
        else
            words+=("$w")
            split=0
        fi
        rest=${trimmed:${#w}}
    done
    if ((!normalized)); then
        words=()
        for ((i = 0; i <= COMP_CWORD; i++)); do
            w=${COMP_WORDS[i]}
            last=$((${#words[@]} - 1))
            if [[ $w == = && $last -ge 0 ]]; then
                words[last]+='='
                eq=1
                split=1
            elif ((eq)); then
                words[last]+=$w
                eq=0
            else
                words+=("$w")
                split=0
            fi
        done
    fi
    cword=$((${#words[@]} - 1))
    cur=${words[cword]}

    @FN@_load ""
    for ((i = 1; i < cword; i++)); do
        @FN@_unquote "${words[i]}"
        w=$REPLY
        if [[ -n $pending ]]; then
            option_names+=("$pending")
            option_values+=("$w")
            pending=""
            continue
        fi
        if ((!end)); then
            if [[ $w == -- ]]; then
                end=1
                continue
            fi
            if [[ $w == -?* ]]; then
                [[ " @VERSION@ " == *" $w "* ]] && return 0
                if [[ $w == *=* ]]; then
                    option_names+=("${w%%=*}")
                    option_values+=("${w#*=}")
                elif [[ -z $subs && " $opts " == *" $w "* ]]; then
                    pending=$w
                fi
                continue
            fi
        fi
        if [[ -n $subs ]]; then
            [[ " $subs " == *" $w "* ]] || return 0
            cmd=${cmd:+$cmd }$w
            @FN@_load "$cmd"
        else
            positionals+=("$w")
            npos=$((npos + 1))
        fi
    done

    prefix=$cur
    if [[ -n $pending ]]; then
        opt=$pending
    elif ((!end)) && [[ $cur == -* ]]; then
        if [[ -z $subs && $cur == -*=* ]]; then
            opt=${cur%%=*}
            prefix=${cur#*=}
            [[ " $opts " == *" $opt "* ]] || return 0
            ((split)) || pre=$opt=
        else
            COMPREPLY=($(compgen -W "$flags $opts" -- "$cur"))
            return 0
        fi
    fi

    if [[ -n $opt ]]; then
        @FN@_option "$cmd:$opt"
    elif [[ -n $subs ]]; then
        COMPREPLY=($(compgen -W "$subs" -- "$cur"))
        return 0
    else
        @FN@_argument "$cmd" "$npos"
    fi

    case $kind in
        file)
            type compopt >/dev/null 2>&1 && compopt -o filenames
            while IFS= read -r w; do
                COMPREPLY+=("$w")
            done < <(compgen -f -- "$prefix")
            ;;
        dir)
            type compopt >/dev/null 2>&1 && compopt -o filenames
            while IFS= read -r w; do
                COMPREPLY+=("$w")
            done < <(compgen -d -- "$prefix")
            ;;
        words)
            COMPREPLY=($(compgen -W "$values" -- "$prefix"))
            ;;
        dynamic)
            while IFS= read -r w; do
                [[ $w == "$prefix"* ]] && COMPREPLY+=("$w")
            done < <(@CALL@ completion suggest -- "$parameter" "$prefix" 2>/dev/null)
            ;;
        variadic|repeated)
            if [[ $kind == repeated ]]; then
                for ((i = 0; i < ${#option_names[@]}; i++)); do
                    if [[ " $aliases " == *" ${option_names[i]} "* ]]; then
                        previous+=("${option_values[i]}")
                    fi
                done
            else
                previous=("${positionals[@]:start}")
            fi
            @FN@_unquote "$prefix"
            prefix=$REPLY
            fragment=${COMP_WORDS[COMP_CWORD]}
            for ((i = 0; i < ${#fragment}; i++)); do
                [[ $COMP_WORDBREAKS == *"${fragment:i:1}"* ]] || break
            done
            if ((i == ${#fragment})); then
                fragment=""
            fi
            @FN@_unquote "$fragment"
            stem=""
            if [[ $prefix == *"$REPLY" ]]; then
                stem=${prefix:0:${#prefix}-${#REPLY}}
            fi
            while IFS= read -r w; do
                [[ $w == "$prefix"* ]] && COMPREPLY+=("${w#"$stem"}")
            done < <(@CALL@ completion suggest -- "$parameter" "$prefix" "${previous[@]}" 2>/dev/null)
            ;;
    esac

    if [[ -n $pre ]]; then
        COMPREPLY=("${COMPREPLY[@]/#/$pre}")
    fi
}

complete -F @FN@ @NAME@
`
            .replace("@FN@", "_" ~ program.name().replaceAll(regex("[^A-Za-z0-9_]"), "_"))
            .replace("@NAME@", quote(program.name()))
            .replace("@CALL@", quote(program.name()))
            .replace("@PROGRAM@", program.name())
            .replace("@VERSION@", versionNames)
            .replace("@LOAD@", load.data.stripRight())
            .replace("@OPTION@", option.data.stripRight())
            .replace("@ARGUMENT@", argument.data.stripRight());
    }
}
