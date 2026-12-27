use strict;
use warnings;
use Test2::V0;

use lib 'lib';
use Cwd qw(abs_path getcwd);
use File::Spec;
use JSON::PP ();
use Agentic::Capability;

my $repo    = abs_path('.');
my $example = File::Spec->catdir( $repo, 'examples', 'logstats' );

my $original_cwd = getcwd();
chdir $example or die "cannot chdir to $example: $!";

END { chdir $original_cwd if defined $original_cwd }

sub run_command {
    my (@command) = @_;

    my $cap = Agentic::Capability->new( profile => 'workspace', root => $example );
    $cap->grant( fs_read => [$repo] );

    my ( $cmd, @args ) = @command;
    my $out = $cap->run_capture( $cmd, \@args );
    return ( $cap->last_status, $out );
}

subtest 'the example application passes its own test suite' => sub {
    local $ENV{PERL5LIB} = File::Spec->catdir( $repo, 'lib' );
    my ( $status, $out ) = run_command( 'prove', '-l', 't' );
    is $status, 0, 'prove -l t succeeded' or diag $out;
};

subtest 'the example application satisfies its policy' => sub {
    local $ENV{PERL5LIB} = File::Spec->catdir( $repo, 'lib' );
    my ( $status, $out ) = run_command(
        'perl',
        File::Spec->catfile( $repo, 'bin', 'agentic-perl-lint' ),
        '--policy', 'policies/logstats.json',
        '--root',   '.',
        'lib', 'bin', 't',
    );
    is $status, 0, 'lint is clean' or diag $out;
    like $out, qr/^ok \(policy: logstats/, 'policy name is reported';
};

subtest 'the example CLI produces the documented JSON' => sub {
    local $ENV{PERL5LIB} = File::Spec->catdir( $repo, 'lib' );
    my ( $status, $out ) = run_command( 'perl', '-Ilib', 'bin/logstats', '--root', '.', 'data/sample.log' );
    is $status, 0, 'cli exited zero' or diag $out;

    my $json = eval { JSON::PP->new->decode($out) };
    is ref $json, 'HASH', 'output is a JSON object' or diag $out;
    is $json->{total}, 6, 'six requests counted';
    is $json->{bytes}, 4838, 'bytes summed';
    is $json->{by_class}{'2xx'}, 3, 'status classes present';
    is $json->{top_paths}[0]{path}, '/index.html', 'top path reported';
};

subtest 'the example CLI refuses files outside its root' => sub {
    local $ENV{PERL5LIB} = File::Spec->catdir( $repo, 'lib' );
    my ( $status, $out ) = run_command( 'perl', '-Ilib', 'bin/logstats', '--root', 'data', 'WHY.md' );
    isnt $status, 0, 'command failed';
    like $out, qr/Agentic::Capability: DENIED fs_read/, 'capability denial is reported';
};

done_testing;
