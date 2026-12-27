use strict;
use warnings;
use Test2::V0;

use lib 'lib';
use Cwd qw(abs_path);
use File::Temp qw(tempdir);
use File::Spec;
use JSON::PP ();
use Agentic::Capability;

my $repo = abs_path('.');
my $cap  = Agentic::Capability->new( profile => 'workspace', root => $repo );

sub run_tool {
    my (@argv) = @_;
    my $out = $cap->run_capture( $^X, [ '-Ilib', @argv ] );
    return ( $cap->last_status, $out );
}

subtest 'agentic-perl-lint reports violations and exits 1' => sub {
    my ( $status, $out ) = run_tool( 'bin/agentic-perl-lint', '--json', 't/fixtures/scan/keep/bad.pm' );
    is $status, 1, 'exit status is 1 when a violation is found';

    my $report = eval { JSON::PP->new->decode($out) };
    is ref $report, 'HASH', 'output is JSON' or diag $out;
    is $report->{ok}, JSON::PP::false(), 'ok is false';
    ok scalar @{ $report->{violations} } >= 1, 'violations are listed';
    is [ sort map { $_->{rule} } @{ $report->{violations} } ],
        ['backtick'], 'the expected rule is reported';
};

subtest 'agentic-perl-lint exits 0 on clean input' => sub {
    my ( $status, $out ) = run_tool( 'bin/agentic-perl-lint', '--policy', 'self', 'lib/Agentic/Contract.pm' );
    is $status, 0, 'exit status is 0';
    like $out, qr/^ok \(policy: self/, 'success message names the policy';
};

subtest 'agentic-perl-lint rejects an unknown policy' => sub {
    my ( $status, $out ) = run_tool( 'bin/agentic-perl-lint', '--policy', 'no-such-policy' );
    isnt $status, 0, 'exit status is non-zero';
    like $out, qr/policy 'no-such-policy' not found/, 'error explains the problem';
};

subtest 'agentic-check gates on both steps' => sub {
    my $dir = abs_path( tempdir( CLEANUP => 1 ) );

    open my $fh, '>', "$dir/ok.pm" or die $!;
    print {$fh} "use strict;\nuse warnings;\nmy \$x = 1;\n";
    close $fh;

    my ( $status, $out ) = run_tool(
        'bin/agentic-check',
        '--policy', 'strict',
        '--root',   $dir,
        '--no-tests',
        '--quiet',
        $dir,
    );
    like $out, qr/ARCHITECTURE FAILED/, 'a policy violation fails the gate';
    like $out, qr/RESULT: NOT VERIFIED/, 'the verdict says not verified';
    is $status, 1, 'exit status is 1';
};

subtest 'agentic-check passes on a clean verified project' => sub {
    my $dir = abs_path( tempdir( CLEANUP => 1 ) );
    mkdir "$dir/lib";

    open my $fh, '>', "$dir/lib/Clean.pm" or die $!;
    print {$fh} "package Clean;\nuse strict;\nuse warnings;\n1;\n";
    close $fh;

    mkdir "$dir/t";
    open my $test, '>', "$dir/t/basic.t" or die $!;
    print {$test} "use strict;\nuse warnings;\nuse Test2::V0;\nok 1, 'always passes';\ndone_testing;\n";
    close $test;

    my ( $status, $out ) = run_tool(
        'bin/agentic-check',
        '--policy', 'default',
        '--root',   $dir,
        '--tests',  't',
        '--quiet',
        $dir,
    );

    my $cap_ws = Agentic::Capability->new( profile => 'workspace', root => $dir );
    my $prove_out = $cap_ws->run_capture( 'prove', [ '-l', 't' ] );

    like $out, qr/architecture\s+PASS/, 'architecture step passed';
    is $status, 0, 'exit status is 0' or diag $out;
    like $out, qr/RESULT: VERIFIED/, 'the verdict says verified';
    is $cap_ws->last_status, 0, 'the child test suite passes' or diag $prove_out;
};

done_testing;
