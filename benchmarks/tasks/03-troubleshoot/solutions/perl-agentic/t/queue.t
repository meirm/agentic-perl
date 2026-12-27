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

is( ( jobq( 'add', 'b', 'second' ) )[0], 0, 'add a second job' );

is( ( jobq( 'list' ) )[0], 0, 'list works' );

$cap->remove_file("$root/$_") for grep { /\.json\z/ } $cap->list_dir($root);

done_testing;
