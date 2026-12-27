use strict;
use warnings;
use Test2::V0;

use JSON::PP ();
use Bench::Acceptance;

# Run from the candidate workspace. JOBQ_BIN defaults to ./bin/jobq
my $bin = $ENV{JOBQ_BIN} || './bin/jobq';
my $dir = "bench-accept-$$";
mkdir $dir or die "cannot create $dir: $!";

END { system( 'rm', '-rf', $dir ) if defined $dir }

my $queue = "$dir/queue";

sub jobq {
    my (@args) = @_;
    return run_cmd( [ $bin, '--root', $queue, @args ] );
}

subtest 'the deliverable exists and runs' => sub {
    ok( -f $bin, "$bin exists" );
    ok( -x $bin, "$bin is executable" );
};

subtest 'add creates a pending job' => sub {
    my ( $status, $out, $err ) = jobq( 'add', 'job-1', 'first payload' );
    is $status, 0, 'add exits zero' or diag $err;
    is $out, '', 'add prints nothing on stdout';

    my $file = "$queue/job-1.json";
    ok( -f $file, 'job file created' ) or return;

    my $job = read_json($file);
    is $job->{id},      'job-1',         'id stored';
    is $job->{payload}, 'first payload', 'payload stored';
    is $job->{state},   'pending',       'initial state is pending';
    like $job->{created}, qr/^\d+$/,     'created is an epoch timestamp';
};

subtest 'list returns a JSON array ordered by creation' => sub {
    my ( $status, $out, $err ) = jobq( 'add', 'job-2', 'second payload' );
    is $status, 0, 'second add exits zero' or diag $err;

    my ( $list_status, $json, $list_err ) = jobq('list');
    is $list_status, 0, 'list exits zero' or diag $list_err;

    my $jobs = eval { JSON::PP->new->decode($json) };
    is ref $jobs, 'ARRAY', 'list prints a JSON array' or diag $json;
    is scalar @$jobs, 2, 'two jobs listed';
    is $jobs->[0]{id}, 'job-1', 'oldest job first';
    is $jobs->[1]{id}, 'job-2', 'newer job second';
};

subtest 'duplicate ids are rejected and leave the existing job intact' => sub {
    my ( $status, $out, $err ) = jobq( 'add', 'job-1', 'clobber' );
    is $status, 2, 'exit status is 2';
    like $err, qr/\S/, 'a message is printed on stderr';

    my $job = read_json("$queue/job-1.json");
    is $job->{payload}, 'first payload', 'existing payload unchanged';
};

subtest 'ids are validated' => sub {
    for my $bad ( '../escape', 'a/b', 'has space', 'dot..dot' ) {
        my ( $status, $out, $err ) = jobq( 'add', $bad, 'payload' );
        is $status, 2, "id '$bad' is rejected";
        like $err, qr/\S/, "id '$bad' reports an error on stderr";
    }
    is [ queue_files($queue) ], [ 'job-1.json', 'job-2.json' ], 'no stray files created';
};

subtest 'done marks a job as done' => sub {
    my ( $status, $out, $err ) = jobq( 'done', 'job-1' );
    is $status, 0, 'done exits zero' or diag $err;

    my $job = read_json("$queue/job-1.json");
    is $job->{state}, 'done', 'state is done';
    is $job->{payload}, 'first payload', 'other fields preserved';
};

subtest 'done with an unknown id fails' => sub {
    my ( $status, $out, $err ) = jobq( 'done', 'nope' );
    is $status, 2, 'exit status is 2';
    like $err, qr/\S/, 'message on stderr';
};

subtest 'an empty queue lists as an empty array' => sub {
    my ( $status, $out, $err ) = run_cmd( [ $bin, '--root', "$dir/empty-queue", 'list' ] );
    is $status, 0, 'list on a fresh root exits zero' or diag $err;
    is $out, "[]\n", 'empty array printed';
};

subtest 'missing arguments are a usage error' => sub {
    my ( $status, $out, $err ) = run_cmd( [ $bin, '--root', $queue, 'add', 'only-id' ] );
    is $status, 2, 'usage error exits 2';
    like $err, qr/\S/, 'usage error explains itself';
};

subtest 'jobs survive a fresh process' => sub {
    my ( $status, $json ) = jobq('list');
    is $status, 0, 'list runs in a new process';
    my $jobs = JSON::PP->new->decode($json);
    is scalar @$jobs, 2, 'both jobs are still present';
};

done_testing;
