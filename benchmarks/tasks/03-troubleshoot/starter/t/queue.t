use strict;
use warnings;
use Test2::V0;
use JSON::PP ();

my $bin  = './bin/jobq';
my $root = "queue-test-$$";

END { system( 'rm', '-rf', $root ) if defined $root }

sub jobq {
    my (@args) = @_;
    my $pid = open my $fh, '-|';
    die "fork failed: $!" unless defined $pid;
    if ( !$pid ) {
        open STDERR, '>&', \*STDOUT;
        exec( $bin, '--root', $root, @args ) or exit 127;
    }
    my $out = do { local $/; <$fh> };
    close $fh;
    return ( $? >> 8, $out );
}

# --- these pass today ---
my ( $status, $out ) = jobq( 'add', 'a', 'first payload' );
is $status, 0, 'add works';

( undef, $out ) = jobq( 'list' );
is [ map { $_->{id} } @{ JSON::PP->new->decode($out) } ], ['a'], 'list shows the job';

# --- these fail today ---
( $status, $out ) = jobq( 'add', 'a', 'second payload' );
is $status, 2, 'a duplicate id is rejected';
like $out, qr/already exists/, 'and reports why';

( undef, $out ) = jobq( 'list' );
my $first = JSON::PP->new->decode($out)->[0];
is $first->{payload}, 'first payload', 'the original job is unchanged';

( $status, $out ) = jobq( 'done', 'a' );
is $status, 0, 'done works';

( undef, $out ) = jobq( 'list' );
my $job = JSON::PP->new->decode($out)->[0];
is $job->{state},   'done',          'state is updated';
is $job->{payload}, 'first payload', 'the payload survives done';
like $job->{created}, qr/^\d+$/,     'the created timestamp survives done';

done_testing;
