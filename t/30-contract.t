use strict;
use warnings;
use Test2::V0;

use lib 'lib';
use feature 'signatures';
no warnings 'experimental::signatures';

use Agentic::Contract;
use Types::Standard qw(Str Int Num Optional Maybe ArrayRef HashRef);

fun slugify => (
    args    => [Str],
    returns => Str,
    code    => sub ($text) {
        ( my $out = lc $text ) =~ s/[^a-z0-9]+/-/g;
        return $out;
    },
);

fun total => (
    args    => [ ArrayRef [Num] ],
    returns => Num,
    code    => sub ($values) {
        my $sum = 0;
        $sum += $_ for @$values;
        return $sum;
    },
);

fun connect_to => (
    named   => { host => Str, port => Int, timeout => Optional[Int] },
    returns => Str,
    code    => sub ($args) {
        return "$args->{host}:$args->{port}";
    },
);

fun positive_only => (
    args        => [Int],
    returns     => Int,
    postcondition => sub ( $result, $input ) { $result > 0 ? 1 : 'result must be positive' },
    code        => sub ($n) { $n },
);

subtest 'valid calls pass through' => sub {
    is slugify('Hello World'), 'hello-world', 'positional argument and return';
    is total( [ 1, 2, 3.5 ] ), 6.5, 'arrayref of numbers';
    is connect_to( { host => 'localhost', port => 8080 } ), 'localhost:8080',
        'named arguments, optional key omitted';
    is connect_to( { host => 'localhost', port => 8080, timeout => 5 } ), 'localhost:8080',
        'named arguments with the optional key present';
    is positive_only(5), 5, 'postcondition satisfied';
};

subtest 'argument type violation carries a structured error' => sub {
    my $err = dies { slugify(undef) };
    isa_ok $err, ['Agentic::Contract::Error'];
    is $err->function, 'slugify',     'function name';
    is $err->phase,    'argument',    'phase';
    is $err->position, 1,             'argument position';
    is $err->expected, 'Str',         'expected type';
    like "$err", qr/Agentic::Contract: slugify: argument 1 must be Str, got undef/, 'message';
    like "$err", qr/at t\/30-contract\.t line \d+/, 'message contains the call site';
};

subtest 'optional positional argument may be omitted' => sub {
    fun with_tail => (
        args    => [ Str, Optional [Int] ],
        returns => Str,
        code    => sub ( $name, $count ) {
            return defined $count ? "$name x$count" : "$name once";
        },
    );

    is with_tail('job'),        'job once', 'trailing Optional[Int] omitted';
    is with_tail( 'job', 3 ),   'job x3',   'trailing Optional[Int] supplied';
    like dies { with_tail() },      qr/expected 1\.\.2 arguments, got 0/, 'too few arguments';
    like dies { with_tail('a', 1, 2) }, qr/expected 1\.\.2 arguments, got 3/, 'too many arguments';
};

subtest 'arity violation' => sub {
    my $err = dies { slugify() };
    is $err->phase, 'arity', 'phase is arity';
    like "$err", qr/expected 1 argument, got 0/, 'message counts arguments';
};

subtest 'return value violation' => sub {
    fun bad_return => (
        args    => [Str],
        returns => Int,
        code    => sub { return 'not a number' },
    );

    my $err = dies { bad_return('x') };
    is $err->phase, 'return', 'phase is return';
    like "$err", qr/bad_return return: return value must be Int, got value 'not a number'/, 'message';
};

subtest 'named arguments' => sub {
    my $missing = dies { connect_to( { host => 'localhost' } ) };
    like "$missing", qr/missing named argument 'port' \(Int\)/, 'missing key is reported';

    my $unknown = dies { connect_to( { host => 'localhost', port => 1, bogus => 2 } ) };
    like "$unknown", qr/unknown named argument 'bogus' \(allowed: host, port, timeout\)/,
        'unknown key is reported';

    my $wrong_type = dies { connect_to( { host => 'localhost', port => 'eighty' } ) };
    like "$wrong_type", qr/named argument 'port' must be Int, got value 'eighty'/, 'wrong type is reported';

    my $not_a_hash = dies { connect_to('localhost') };
    is $not_a_hash->phase, 'arity', 'wrong shapes are arity errors';
};

subtest 'postcondition' => sub {
    my $err = dies { positive_only(-3) };
    is $err->phase, 'postcondition', 'phase is postcondition';
    like "$err", qr/postcondition failed: result must be positive/, 'custom message is used';
};

subtest 'anonymous contracts and helpers' => sub {
    my $checked = contract( 'double', args => [Int], returns => Int, code => sub { $_[0] * 2 } );
    is $checked->(21), 42, 'contract() returns a checked coderef';

    is validate( 'Int', 5 ), undef, 'validate() returns undef for valid values';
    like validate( 'Int', 'x' ), qr/must be Int, got value 'x'/, 'validate() explains failures';

    is assert_type( 'Str', 'ok' ), 'ok', 'assert_type() returns the value';
    my $err = dies { assert_type( 'Int', 'abc' ) };
    like "$err", qr/value must be Int, got value 'abc'/, 'assert_type() dies with an explanation';
};

subtest 'unknown type names are rejected at definition time' => sub {
    like dies {
        contract( 'nope', args => ['NotAType'], code => sub { } );
    }, qr/invalid type constraint \(NotAType\)/, 'definition error names the bad type';
};

subtest 'contracts can be disabled at runtime' => sub {
    local $Agentic::Contract::ENABLED = 0;
    is slugify('NOT VALID PER TYPE'), 'not-valid-per-type', 'checks are skipped when enforcement is disabled';
};

done_testing;
