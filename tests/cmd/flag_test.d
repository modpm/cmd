module cmd.flag_test;

import core.exception : AssertError;

import fluent.asserts;

import cmd.flag;

@("Reject invalid flag constructor names")
unittest {
    expect({ new Flag(null, null, "d"); }).to.throwException!AssertError;
    expect({ new Flag("ab", "verbose", "d"); }).to.throwException!AssertError;
    expect({ new Flag("", "verbose", "d"); }).to.throwException!AssertError;
    expect({ new Flag("v", "", "d"); }).to.throwException!AssertError;
    expect({ new Flag(null, "", "d"); }).to.throwException!AssertError;
}

@("Parse a short and long flag name")
unittest {
    auto flag = Flag.fromString("-v, --verbose", "Verbose output");
    expect(flag.shortName).to.equal("v");
    expect(flag.longName).to.equal("verbose");
    expect(flag.description).to.equal("Verbose output");
}

@("Parse flags with a single name")
unittest {
    auto onlyLong = Flag.fromString("--verbose", "d");
    expect(onlyLong.shortName).to.beNull;
    expect(onlyLong.longName).to.equal("verbose");

    auto onlyShort = Flag.fromString("-v", "d");
    expect(onlyShort.shortName).to.equal("v");
    expect(onlyShort.longName).to.beNull;
}

@("Accept reordered names and whitespace around commas")
unittest {
    foreach (format; ["--verbose, -v", "-v,--verbose", "  -v ,  --verbose  ", "  --verbose,-v  "]) {
        auto flag = Flag.fromString(format, "d");
        expect(flag.shortName).to.equal("v");
        expect(flag.longName).to.equal("verbose");
    }
}

@("Reject malformed flag definitions")
unittest {
    expect({ Flag.fromString("-a, -b, --c", "d"); }).to.throwException!AssertError;
    expect({ Flag.fromString("-a,-b,-c,-d", "d"); }).to.throwException!AssertError;
    expect({ Flag.fromString("--ver bose", "d"); }).to.throwException!AssertError;
    expect({ Flag.fromString("a", "d"); }).to.throwException!AssertError;
}

@("Reject multiple short names in a flag definition")
unittest {
    expect({ Flag.fromString("-a, -b", "d"); }).to.throwException!AssertError;
}

@("Reject multiple long names in a flag definition")
unittest {
    expect({ Flag.fromString("--first, --second", "d"); }).to.throwException!AssertError;
}

@("Format a flag with both names")
unittest {
    auto both = new Flag("v", "verbose", "d");
    expect(both.formattedName()).to.equal("-v, --verbose");
    expect(both.formattedName(true)).to.equal("-v, --verbose");
    expect(both.formattedName(false)).to.equal("-v, --verbose");
}

@("Format a short-only flag")
unittest {
    auto onlyShort = new Flag("v", null, "d");
    expect(onlyShort.formattedName()).to.equal("-v");
    expect(onlyShort.formattedName(true)).to.equal("-v");
}

@("Format and align a long-only flag")
unittest {
    auto onlyLong = new Flag(null, "verbose", "d");
    expect(onlyLong.formattedName()).to.equal("--verbose");
    expect(onlyLong.formattedName(false)).to.equal("--verbose");
    expect(onlyLong.formattedName(true)).to.equal("    --verbose");
}

@("Match prefixed and unprefixed flag names")
unittest {
    auto flag = new Flag("v", "verbose", "d");
    expect(flag.matches("--verbose")).to.equal(true);
    expect(flag.matches("-v")).to.equal(true);
    expect(flag.matches("verbose")).to.equal(true);
    expect(flag.matches("v")).to.equal(true);
}

@("Reject incorrect prefixes and absent names")
unittest {
    auto flag = new Flag("v", "verbose", "d");
    expect(flag.matches("--v")).to.equal(false);
    expect(flag.matches("-verbose")).to.equal(false);
    expect(flag.matches("--x")).to.equal(false);
    expect(flag.matches("-x")).to.equal(false);
    expect(flag.matches("x")).to.equal(false);
    expect(flag.matches("--")).to.equal(false);
    expect(flag.matches("-")).to.equal(false);
    expect(flag.matches("")).to.equal(false);
    expect(flag.matches(null)).to.equal(false);
}

@("Match only valid names for long-only flags")
unittest {
    auto onlyLong = new Flag(null, "verbose", "d");
    expect(onlyLong.matches("--verbose")).to.equal(true);
    expect(onlyLong.matches("verbose")).to.equal(true);
    expect(onlyLong.matches("-v")).to.equal(false);
    expect(onlyLong.matches("v")).to.equal(false);
    expect(onlyLong.matches("-")).to.equal(false);
    expect(onlyLong.matches(null)).to.equal(false);
}

@("Match only valid names for short-only flags")
unittest {
    auto onlyShort = new Flag("v", null, "d");
    expect(onlyShort.matches("-v")).to.equal(true);
    expect(onlyShort.matches("v")).to.equal(true);
    expect(onlyShort.matches("--v")).to.equal(false);
    expect(onlyShort.matches("-x")).to.equal(false);
    expect(onlyShort.matches("verbose")).to.equal(false);
    expect(onlyShort.matches(null)).to.equal(false);
}

@("Compare flags by name rather than description")
unittest {
    auto a = new Flag("v", "verbose", "one");
    auto b = new Flag("v", "verbose", "two");
    auto c = new Flag("v", null, "one");
    auto d = new Flag(null, "verbose", "one");

    expect(a).to.equal(a);
    expect(a).to.equal(b);
    expect(a.toHash()).to.equal(b.toHash());
    expect(a).to.not.equal(c);
    expect(a).to.not.equal(d);
    expect(c).to.not.equal(d);
    expect(a.opEquals(new Object())).to.equal(false);
}

@("Use equivalent flags as associative array keys")
unittest {
    auto a = new Flag("v", "verbose", "one");
    auto b = new Flag("v", "verbose", "two");
    auto c = new Flag("q", "quiet", "one");

    uint[Flag] counts;
    counts[a] = 2;
    expect(counts[b]).to.equal(2);
    expect(c in counts).to.beNull;
    counts[b] = 5;
    expect(counts.length).to.equal(1);
    expect(counts[a]).to.equal(5);
}
