use strict;
use warnings;
use Test2::V0;

use lib 'lib';
use Agentic::Architecture;

# Rules off by default in this test file; each test switches on what it checks.
my %OFF = map { $_ => 0 } keys %{ Agentic::Architecture->default_rules };
$OFF{require_use}   = [];
$OFF{forbid_modules} = [];
$OFF{layers}        = [];
$OFF{exclude_paths} = [];
$OFF{allow_system_in} = [];

sub arch {
    my (%rules) = @_;
    return Agentic::Architecture->new( policy => { name => 'test', rules => { %OFF, %rules } } );
}

sub rules_hit {
    my ( $source, $rules, $filename ) = @_;
    my @v = arch( %{ $rules || {} } )->check_source( $source,
        filename => ( $filename // 'lib/App/Sample.pm' ) );
    return [ sort map { $_->{rule} } @v ];
}

subtest 'string eval is forbidden, block eval is fine' => sub {
    is rules_hit('use strict; use warnings; my $y = eval $x;', { string_eval => 1 }),
        ['string_eval'], 'string eval flagged';
    is rules_hit('use strict; use warnings; eval { die "x" };', { string_eval => 1 }),
        [], 'block eval allowed';
    is rules_hit('use strict; use warnings; my $h = { eval => 1 };', { string_eval => 1 }),
        [], 'hash key named eval is not a call';
};

subtest 'shell execution constructs' => sub {
    is rules_hit('use strict; use warnings; my @o = `ls -l`;', { backtick => 1 }),
        ['backtick'], 'backticks flagged';
    is rules_hit('use strict; use warnings; my @o = qx(ls);', { backtick => 1 }),
        ['backtick'], 'qx flagged';
    is rules_hit('use strict; use warnings; system("rm", "-rf", "/tmp/x");', { system_exec => 1 }),
        ['system_exec'], 'system flagged';
    is rules_hit('use strict; use warnings; $obj->system("ok");', { system_exec => 1 }),
        [], 'method call named system is not a builtin call';
    is rules_hit(q{use strict; use warnings; open my $fh, "-|", "ls" or die;}, { shell_pipe_open => 1 }),
        ['shell_pipe_open'], 'pipe open flagged';
    is rules_hit('use strict; use warnings; open my $fh, ">", $file or die;', { two_arg_open => 1 }),
        [], 'three-argument open allowed';
    is rules_hit('use strict; use warnings; open my $fh, ">$file" or die;', { two_arg_open => 1 }),
        ['two_arg_open'], 'two-argument open flagged';
};

subtest 'other forbidden constructs' => sub {
    is rules_hit('use strict; use warnings; goto DONE;', { goto => 1 }), ['goto'], 'goto flagged';
    is rules_hit('use strict; use warnings; tie my %h, "Foo";', { tie => 1 }), ['tie'], 'tie flagged';
    is rules_hit('use strict; use warnings; require $module;', { dynamic_require => 1 }),
        ['dynamic_require'], 'dynamic require flagged';
    is rules_hit('use strict; use warnings; use Data::Dumper;', { dynamic_require => 1 }),
        [], 'static use is fine';
    is rules_hit('require 5.012000; use strict; use warnings;', { dynamic_require => 1 }),
        [], 'a version require is not a dynamic require';
    is rules_hit('use strict; use warnings; no strict "refs";', { no_strict => 1 }),
        ['no_strict'], 'no strict flagged';
    is rules_hit('use strict; use warnings; no warnings;', { no_strict => 1 }),
        ['no_strict'], 'bare no warnings flagged';
    is rules_hit(q{use strict; use warnings; no warnings 'experimental::signatures';}, { no_strict => 1 }),
        [], 'a targeted no warnings category is allowed';
    is rules_hit('use strict; use warnings; my $h = { goto => 1, tie => 2 };', { goto => 1, tie => 1 }),
        [], 'hash keys named goto/tie are not calls';
    is rules_hit('use strict; use warnings; my $n = *{"glob"};', { symbolic_ref => 1 }),
        ['symbolic_ref'], 'typeglob dereference flagged';
};

subtest 'required pragmas' => sub {
    is rules_hit('my $x = 1;', { require_use => [ 'strict', 'warnings' ] }),
        [ 'require_use', 'require_use' ], 'both pragmas missing';
    is rules_hit('use strict; use warnings; my $x = 1;', { require_use => [ 'strict', 'warnings' ] }),
        [], 'both pragmas present';
    is rules_hit('use Agentic::Strict; my $x = 1;', { require_use => [ 'strict', 'warnings' ] }),
        [], 'Agentic::Strict satisfies both';
    is rules_hit('my $x = 1;', { require_use => ['Agentic::Strict'] }),
        ['require_use'], 'Agentic::Strict can be required by name';
};

subtest 'metrics' => sub {
    my $long = "sub big {\n" . ( "    my \$x = 1;\n" x 40 ) . "}\n";
    is rules_hit("use strict; use warnings;\n$long", { max_sub_lines => 10 }),
        ['max_sub_lines'], 'long sub flagged';
    is rules_hit("use strict; use warnings;\n$long", { max_sub_lines => 100 }),
        [], 'long sub allowed with a larger limit';

    my $complex = 'sub branchy { my $x = shift; '
        . join( ' ', map { "if (\$_$_) { \$x++ }" } 1 .. 12 ) . ' return $x }';
    is rules_hit("use strict; use warnings;\n$complex", { max_complexity => 8 }),
        ['max_complexity'], 'complex sub flagged';

    my $nested = 'sub deep { my $x = shift; if ($x) { if ($x) { if ($x) { if ($x) { return 1 } } } } }';
    is rules_hit("use strict; use warnings;\n$nested", { max_nesting => 3 }),
        ['max_nesting'], 'deep nesting flagged';
    is rules_hit("use strict; use warnings;\n$nested", { max_nesting => 6 }),
        [], 'deep nesting allowed with a larger limit';

    my $many = "use strict; use warnings;\n" . ( "my \$x = 1;\n" x 30 );
    is rules_hit($many, { max_file_lines => 10 }), ['max_file_lines'], 'long file flagged';
};

subtest 'module boundaries' => sub {
    is rules_hit("use strict; use warnings;\nuse DBI;", { forbid_modules => ['DBI'] }),
        ['forbid_modules'], 'forbidden module flagged';
    is rules_hit("use strict; use warnings;\nuse DBIx::Class;", { forbid_modules => ['DBI'] }),
        ['forbid_modules'], 'prefix match flags DBIx::Class';
    is rules_hit("use strict; use warnings;\nuse JSON::PP;", { forbid_modules => ['DBI'] }),
        [], 'unrelated module allowed';

    my $layers = [ { path => 'lib/App/Domain', may_use => ['App::Domain'], forbid_modules => [] } ];
    my $domain = 'lib/App/Domain/Sample.pm';
    is rules_hit("use strict; use warnings;\nuse App::Repo;", { layers => $layers }, $domain),
        ['layers'], 'layer may not use a module outside its allowlist';
    is rules_hit("use strict; use warnings;\nuse App::Domain::Thing;", { layers => $layers }, $domain),
        [], 'layer may use its own namespace';
    is rules_hit("use strict; use warnings;\nuse JSON::PP;", { layers => $layers }, $domain),
        [], 'core and pragma modules are always allowed';
    is rules_hit("use strict; use warnings;\nuse App::Repo;", { layers => $layers }),
        [], 'layer rules do not apply outside the layer directory';
};

subtest 'policy files' => sub {
    my $default = Agentic::Architecture->new( policy => 'default' );
    is $default->name, 'default', 'default policy loads by name';
    ok $default->rule('string_eval'), 'default policy forbids string eval';

    my $strict = Agentic::Architecture->new( policy => 'strict' );
    is $strict->name, 'strict', 'strict policy loads by name';
    ok $strict->rule('max_sub_lines') <= 30, 'strict policy has tight limits';

    my $path = File::Spec->catfile( 'policies', 'default.json' );
    my $by_path = Agentic::Architecture->new( policy => $path );
    is $by_path->name, 'default', 'policy loads from an explicit path';

    like dies { Agentic::Architecture->new( policy => 'no-such-policy' ) },
        qr/not found/, 'unknown policy name dies';
    like dies { Agentic::Architecture->new( policy => { name => 'x', rules => { made_up => 1 } } ) },
        qr/unknown policy rule 'made_up'/, 'unknown rule name dies';
};

subtest 'reporting' => sub {
    my $a = arch( backtick => 1 );
    my @v = $a->check_source( 'use strict; use warnings; my @x = `ls`;', filename => 'lib/X.pm' );
    like $a->report(@v), qr{lib/X\.pm:1: \[ERROR\] backtick:}, 'violation formats with file, line, rule';
};

subtest 'excluded paths are skipped when scanning a tree' => sub {
    my $a = Agentic::Architecture->new(
        policy => {
            name  => 'test',
            rules => {
                %OFF, backtick => 1, exclude_paths => ['skip/**'], require_use => [],
            },
        },
        root => 't/fixtures/scan',
    );
    my @v = $a->check_paths('t/fixtures/scan');
    is [ map { $_->{file} } @v ], ['t/fixtures/scan/keep/bad.pm'], 'only non-excluded files are checked';
};

done_testing;
