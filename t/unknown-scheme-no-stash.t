use strict;
use warnings;

use File::Temp qw(tempdir);
use Test::More;
use URI      ();
use URI::urn ();

# Probing for the implementor of a scheme or URN namespace that has no
# class must not leave a package stash behind for each distinct name.

sub count_stashes {
    no strict 'refs';
    my $pkg = shift;
    return scalar grep {/::\z/} keys %{"${pkg}::"};
}

{
    URI->new("xwarmup:foo");    # load the modules any foreign URI needs
    URI->new("urn:xwarmup:foo");
}

{
    my $before = count_stashes('URI');
    URI->new("xunknown$_:foo") for 1 .. 50;
    is(count_stashes('URI'), $before, 'no stash created for unknown schemes');
    ok(URI->new('xunknown1:foo')->isa('URI::_foreign'), 'still a foreign URI');
}

{
    my $before = count_stashes('URI::urn');
    URI->new("urn:xunknown$_:foo") for 1 .. 50;
    is(count_stashes('URI::urn'), $before, 'no stash created for unknown NIDs');
    is(ref URI->new('urn:xunknown1:foo'), 'URI::urn', 'falls back to URI::urn');
}

{
    is(ref URI->new('http://example.com/'), 'URI::http', 'known scheme loads');
    is(ref URI->new('urn:isbn:0395363411'), 'URI::urn::isbn', 'known NID loads')
        if eval { require Business::ISBN; 1 };
    is(ref URI->new('urn:oid:1.2.3'), 'URI::urn::oid', 'known NID loads');
}

{
    # A class defined in-process, without a file in @INC, is still found.
    package URI::xinline;
    our @ISA = ('URI::_foreign');

    package main;
    is(ref URI->new('xinline:foo'), 'URI::xinline', 'preloaded class is used');
}

{
    # The negative cache of failed loads is bounded, but a recently failed
    # scheme is still not looked up again.
    require URI::_foreign;
    my $count = 0;
    local @INC = (sub { ++$count; return });
    URI->new("xbounded$_:foo") for 1 .. 2500;
    is($count, 2500, 'each distinct unknown scheme searched @INC once');
    $count = 0;
    URI->new('xbounded2500:foo');
    is($count, 0, 'most recent failure is still cached');
    URI->new('xbounded1:foo');
    is($count, 1, 'old failures are evicted, so the cache is bounded');
}

{
    # The same holds for the cache of URN namespace lookups.
    my $count = 0;
    local @INC = (sub { ++$count; return });
    URI->new("urn:xbounded$_:foo") for 1 .. 2500;
    is($count, 2500, 'each distinct unknown NID searched @INC once');
    $count = 0;
    URI->new('urn:xbounded2500:foo');
    is($count, 0, 'most recent NID is still cached');
    URI->new('urn:xbounded1:foo');
    is($count, 1, 'old NIDs are evicted, so the cache is bounded');
}

{
    # Names too long to be a module file are not looked up at all.
    my $count = 0;
    local @INC = (sub { ++$count; return });
    my $long = 'x' x 5000;
    ok(URI->new("$long:foo")->isa('URI::_foreign'), 'long scheme is foreign');
    is(ref URI->new("urn:$long:foo"), 'URI::urn', 'long NID falls back');
    is($count, 0, 'no @INC search for names that cannot be a module');
}

{
    # A scheme or NID module that fails to compile must not make URI->new
    # die once the caches have been cleared.
    my $dir = tempdir(CLEANUP => 1);
    mkdir "$dir/URI";
    mkdir "$dir/URI/urn";
    for my $file ('URI/xmissingdep.pm', 'URI/urn/xmissingdep.pm') {
        open my $fh, '>', "$dir/$file" or die "$file: $!";
        print {$fh} "BEGIN { require URI::NoSuch::Dependency }\n1;\n";
        close $fh;
    }
    for my $file ('URI/xsyntax.pm', 'URI/urn/xsyntax.pm') {
        open my $fh, '>', "$dir/$file" or die "$file: $!";
        print {$fh} "use strict; \$undeclared = 1;\n1;\n";
        close $fh;
    }
    local @INC = ($dir, @INC);

    # Enough distinct names to clear both caches (capped at 1000 entries).
    my $fill = sub {
        URI->new("xfill$_[0]$_:foo")     for 1 .. 2500;
        URI->new("urn:xfill$_[0]$_:foo") for 1 .. 2500;
    };

    for my $round (1, 2) {
        ok(
            eval { URI->new('xmissingdep:foo')->isa('URI::_foreign') },
            "scheme with missing dependency is foreign (round $round)"
        ) or diag $@;
        is(eval { ref URI->new('urn:xmissingdep:foo') },
            'URI::urn', "NID with missing dependency falls back (round $round)")
            or diag $@;
        $fill->($round);
    }

    ok(!eval { URI->new('xsyntax:foo');     1 }, 'compile error is reported');
    ok(!eval { URI->new('urn:xsyntax:foo'); 1 },
        'NID compile error is reported');
    for my $round (1, 2) {
        ok(
            eval { URI->new('xsyntax:foo')->isa('URI::_foreign') },
            "scheme that failed to compile is then foreign (round $round)"
        ) or diag $@;
        is(eval { ref URI->new('urn:xsyntax:foo') },
            'URI::urn',
            "NID that failed to compile then falls back (round $round)")
            or diag $@;
        $fill->("s$round");
    }
}

{
    # The length limit applies to names that cannot be a module file only.
    my $count = 0;
    local @INC = (sub { ++$count; return });
    for my $case ([252, 1], [253, 0]) {
        my ($len, $want) = @$case;
        $count = 0;
        URI->new(('y' x $len) . ':foo');
        is($count, $want, "scheme of length $len searched $want times");
        $count = 0;
        URI->new('urn:' . ('y' x $len) . ':foo');
        is($count, $want, "NID of length $len searched $want times");
    }
}

{
    # A long class defined in-process is still found.
    my $name = 'z' x 250;
    no strict 'refs';
    @{"URI::${name}::ISA"}      = ('URI::_foreign');
    @{"URI::urn::${name}::ISA"} = ('URI::urn');
    is(ref URI->new("$name:foo"),     "URI::$name", 'long preloaded scheme');
    is(ref URI->new("urn:$name:foo"), "URI::urn::$name", 'long preloaded NID');
}

{
    # Illegal NIDs are not looked up, and warn once per NID under -w.
    my $count = 0;
    local @INC = (sub { ++$count; return });
    my @warnings;
    local $SIG{__WARN__} = sub { push @warnings, @_ };
    local $^W = 1;
    is(ref URI->new('urn:-xillegal:foo'), 'URI::urn', 'illegal NID falls back')
        for 1 .. 3;
    is($count, 0, 'no @INC search for an illegal NID');
    is(scalar(grep {/Illegal namespace identifier/} @warnings),
        1, 'illegal NID warns once');
}

{
    # A module that loads but returns false is run only once.
    my $dir = tempdir(CLEANUP => 1);
    mkdir "$dir/URI";
    mkdir "$dir/URI/urn";
    for my $file ('URI/xfalse.pm', 'URI/urn/xfalse.pm') {
        open my $fh, '>', "$dir/$file" or die "$file: $!";
        print {$fh} "\$main::xfalse_runs{'$file'}++;\n0;\n";
        close $fh;
    }
    local @INC = ($dir, @INC);
    our %xfalse_runs;
    for (1 .. 3) {
        eval { URI->new('xfalse:foo') };
        eval { URI->new('urn:xfalse:foo') };

        # Clearing the bounded caches must not get the module run again.
        URI->new("xfalsefill$_:foo")     for 1 .. 1500;
        URI->new("urn:xfalsefill$_:foo") for 1 .. 1500;
    }
    is($xfalse_runs{'URI/xfalse.pm'},     1, 'false scheme module run once');
    is($xfalse_runs{'URI/urn/xfalse.pm'}, 1, 'false NID module run once');
    ok(URI->new('xfalse:foo')->isa('URI::_foreign'), 'then foreign');
    is(ref URI->new('urn:xfalse:foo'), 'URI::urn', 'then falls back');
}

done_testing;
