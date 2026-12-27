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


subtest 'stats on an empty queue' => sub {
    my ( $status, $out, $err ) = run_cmd( [ $bin, '--root', "$dir/stats-empty", 'stats' ] );
    is $status, 0, 'stats exits zero' or diag $err;

    my $stats = eval { JSON::PP->new->decode($out) };
    is ref $stats, 'HASH', 'stats prints a JSON object' or diag $out;
    is $stats->{total},   0, 'no jobs';
    is $stats->{pending}, 0, 'no pending jobs';
    is $stats->{done},    0, 'no done jobs';
    ok exists $stats->{oldest_pending_age_seconds}, 'the key is present';
    is $stats->{oldest_pending_age_seconds}, undef, 'and null';
};

subtest 'stats counts states' => sub {
    my $root = "$dir/stats-queue";

    run_cmd( [ $bin, '--root', $root, 'add', 's1', 'one' ] );
    run_cmd( [ $bin, '--root', $root, 'add', 's2', 'two' ] );
    run_cmd( [ $bin, '--root', $root, 'done', 's1' ] );

    my ( $status, $out, $err ) = run_cmd( [ $bin, '--root', $root, 'stats' ] );
    is $status, 0, 'stats exits zero' or diag $err;

    my $stats = eval { JSON::PP->new->decode($out) };
    is $stats->{total},   2, 'two jobs';
    is $stats->{pending}, 1, 'one pending';
    is $stats->{done},    1, 'one done';

    ok $stats->{oldest_pending_age_seconds} >= 0, 'age of the oldest pending job is a number';

    my ( $list_status, $json ) = run_cmd( [ $bin, '--root', $root, 'list' ] );
    is $list_status, 0, 'list exits zero';
    my $jobs = JSON::PP->new->decode($json);
    my $pending = ( grep { $_->{state} eq 'pending' } @$jobs )[0];
    my $expected = time() - $pending->{created};
    ok abs( $stats->{oldest_pending_age_seconds} - $expected ) <= 1,
        'age is computed from the created timestamp of the oldest pending job';
};

subtest 'list --state filters' => sub {
    my $root = "$dir/filter-queue";

    run_cmd( [ $bin, '--root', $root, 'add', 'f1', 'one' ] );
    run_cmd( [ $bin, '--root', $root, 'add', 'f2', 'two' ] );
    run_cmd( [ $bin, '--root', $root, 'done', 'f2' ] );

    my ( $pending_status, $pending_json, $err ) = run_cmd( [ $bin, '--root', $root, 'list', '--state', 'pending' ] );
    is $pending_status, 0, 'filtered list exits zero' or diag $err;
    my $pending = JSON::PP->new->decode($pending_json);
    is [ map { $_->{id} } @$pending ], ['f1'], 'only pending jobs listed';

    my ( $done_status, $done_json ) = run_cmd( [ $bin, '--root', $root, 'list', '--state', 'done' ] );
    is $done_status, 0, 'done filter exits zero';
    my $done = JSON::PP->new->decode($done_json);
    is [ map { $_->{id} } @$done ], ['f2'], 'only done jobs listed';
};

subtest 'list --state with an unknown value is a usage error' => sub {
    my ( $status, $out, $err ) = run_cmd( [ $bin, '--root', "$dir/filter-queue", 'list', '--state', 'bogus' ] );
    is $status, 2, 'exit status is 2';
    like $err, qr/\S/, 'message on stderr';
};

done_testing;
