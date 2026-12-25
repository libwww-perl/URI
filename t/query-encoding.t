use strict;
use warnings;

use Test::More;
use URI ();

my $latin1     = "\xE9";
my $utf8_bytes = "\xC3\xA9";
my $character  = "\xE9";
utf8::upgrade($character);
my $cyrillic = "\x{433}\x{434}\x{435}";

my $u = URI->new('http://example.test/?foo=%D0%B0%D0%B1%D0%B2#frag');
$u->query_param(bar => $cyrillic);
is(
    $u->as_string,
    'http://example.test/?foo=%D0%B0%D0%B1%D0%B2&bar=%D0%B3%D0%B4%D0%B5#frag',
    'adding a character value preserves existing UTF-8 octets'
);
is($u->query_param('foo'),
    "\xD0\xB0\xD0\xB1\xD0\xB2", 'the getter still returns octets');
is(
    $u->query_param(bar => $character),
    "\xD0\xB3\xD0\xB4\xD0\xB5",
    'setter returns the previous octets'
);
is(
    $u->query,
    'foo=%D0%B0%D0%B1%D0%B2&bar=%C3%A9',
    'replacement preserves unrelated octets'
);
is($u->query_param_delete('bar'), $utf8_bytes, 'delete returns stored octets');
is($u->query, 'foo=%D0%B0%D0%B1%D0%B2', 'delete preserves unrelated field');

$u->query_form(
    [
        $latin1    => $character,
        $character => $latin1,
        raw        => $utf8_bytes,
        unicode    => $cyrillic
    ]
);
is(
    $u->query,
    '%E9=%C3%A9&%C3%A9=%E9&raw=%C3%A9&unicode=%D0%B3%D0%B4%D0%B5',
    'raw and character keys and values remain distinct'
);
is_deeply(
    [$u->query_form],
    [
        $latin1     => $utf8_bytes,
        $utf8_bytes => $latin1,
        raw         => $utf8_bytes,
        unicode     => "\xD0\xB3\xD0\xB4\xD0\xB5"
    ],
    'mixed form round trips as bytes'
);
is($u->query_param_delete($latin1), $utf8_bytes, 'remove raw octet key');
is($u->query_param($utf8_bytes), $latin1, 'distinct UTF-8 octet key remains');
$u->query_form(
    [unicode => $cyrillic, raw => $utf8_bytes, $latin1 => $character]);
is(
    $u->query,
    'unicode=%D0%B3%D0%B4%D0%B5&raw=%C3%A9&%E9=%C3%A9',
    'mixed form in reverse field order'
);
$u->query_form(
    [accent => $latin1, accent => $character, flag => undef, empty => ''], ';');
is(
    $u->query,
    'accent=%E9;accent=%C3%A9;flag;empty=',
    'repeated keys, valueless and empty with explicit separator'
);
$u->query_param_append(accent => $cyrillic);
is(
    $u->query,
    'accent=%E9;accent=%C3%A9;flag;empty=;accent=%D0%B3%D0%B4%D0%B5',
    'appending preserves octets, delimiter and valueless field'
);
is_deeply(
    [$u->query_param('accent')],
    [$latin1, $utf8_bytes, "\xD0\xB3\xD0\xB4\xD0\xB5"],
    'values remain distinct and ordered'
);

$u->query_form([a => ' !&=+#%', b => "\x00\x7F", c => $character], '&');
is(
    $u->query,
    'a=+!%26%3D%2B%23%25&b=%00%7F&c=%C3%A9',
    'ASCII escaping, spaces, percent and controls unchanged'
);
$u->query_form([a => $latin1, b => $utf8_bytes], '&');
is($u->query, 'a=%E9&b=%C3%A9', 'raw-only query unchanged');
$u->query_form([a => $character, b => $cyrillic], '&');
is($u->query, 'a=%C3%A9&b=%D0%B3%D0%B4%D0%B5',
    'character-only query unchanged');

done_testing;
