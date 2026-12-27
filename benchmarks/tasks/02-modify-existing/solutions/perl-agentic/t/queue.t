use lib 'lib';
use Agentic::Strict;
use Test2::V0;
use Agentic::Capability;
use Cwd qw(abs_path);
use JSON::PP ();

my $cap  = Agentic::Capability->new( profile => 'workspace', root => abs_path('.') );
my $root = 'queue-test-' . $$;

sub jobq {
    my (@args) = @_;
    my $out = $cap->run_capture( 'perl', [ '-Ilib', 'bin/jobq', '--root', $root, @args ] );
    return ( $cap->last_status, $out );
}

sub list_jobs {
    my ( $status, $out ) = jobq('list');
    return () unless $status == 0;
    return @{ JSON::PP->new->decode($out) };
}

is( ( jobq( 'add', 'a', 'first payload' ) )[0], 0, 'add works' );

my @jobs = list_jobs();
is [ map { $_->{id} } @jobs ], ['a'], 'list shows the job';

is( ( jobq( 'add', 'a', 'second payload' ) )[0], 2, 'a duplicate id is rejected' );
is( ( list_jobs() )[0]{payload}, 'first payload', 'the original job is unchanged' );

is( ( jobq( 'done', 'a' ) )[0], 0, 'done works' );

my $job = ( list_jobs() )[0];
is $job->{state},   'done',          'state is updated';
is $job->{payload}, 'first payload', 'the payload survives done';

my ( $stats_status, $stats_json ) = jobq('stats');
is $stats_status, 0, 'stats works';
my $stats = JSON::PP->new->decode($stats_json);
is $stats->{total},   1,       'stats total';
is $stats->{done},    1,       'stats done';
is $stats->{pending}, 0,       'stats pending';
is $stats->{oldest_pending_age_seconds}, undef, 'no pending job means a null age';

is( ( jobq( 'add', 'b', 'second' ) )[0], 0, 'add a pending job' );
( undef, $stats_json ) = jobq('stats');
$stats = JSON::PP->new->decode($stats_json);
ok $stats->{oldest_pending_age_seconds} >= 0, 'age of the pending job is numeric';

is( ( jobq( 'list', '--state', 'done' ) )[0], 0, 'filtered list works' );
is( ( jobq( 'list', '--state', 'bogus' ) )[0], 2, 'unknown state is rejected' );

$cap->remove_file("$root/$_") for grep { /\.json\z/ } $cap->list_dir($root);

done_testing;
