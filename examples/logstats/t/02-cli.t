use Agentic::Strict;
use Test2::V0;
use lib 'lib';
use File::Temp qw(tempdir);
use File::Spec;
use Cwd qw(getcwd abs_path);
use LogStats::Cli;

my $dir = abs_path( tempdir( CLEANUP => 1 ) );
my $log = File::Spec->catfile( $dir, 'access.log' );
my $sample = do {
    open my $fh, '<', 'data/sample.log' or die "cannot read sample log: $!";
    local $/;
    <$fh>;
};

subtest 'run writes JSON for a log inside the root' => sub {
    open my $fh, '>', $log or die $!;
    print {$fh} $sample;
    close $fh;

    my $status = LogStats::Cli::run( { root => $dir, file => 'access.log' } );
    is $status, 0, 'run returns zero';
};

subtest 'run writes to a file when out is given' => sub {
    my $status = LogStats::Cli::run( { root => $dir, file => 'access.log', out => 'summary.json' } );
    is $status, 0, 'run returns zero';
    ok( -f File::Spec->catfile( $dir, 'summary.json' ), 'output file created' );
};

subtest 'contracts reject a missing named argument' => sub {
    my $err = dies { LogStats::Cli::run( { root => $dir } ) };
    like "$err", qr/missing named argument 'file'/, 'missing file argument is reported';
};

subtest 'capability refuses a log outside the root' => sub {
    my $err = dies { LogStats::Cli::run( { root => $dir, file => '../escape.log' } ) };
    like "$err", qr/DENIED fs_read/, 'read outside the root is denied';
};

subtest 'a malformed log line aborts with the line number' => sub {
    open my $fh, '>', $log or die $!;
    print {$fh} "garbage\n";
    close $fh;

    my $err = dies { LogStats::Cli::run( { root => $dir, file => 'access.log' } ) };
    like "$err", qr/line 1: unparseable log line/, 'error names the line';
};

done_testing;
