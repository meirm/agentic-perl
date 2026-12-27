use strict;
use warnings;
use Test2::V0;

my $bin = './bin/jobq';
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

my ( $status, $out ) = jobq( 'add', 'a', 'first' );
is $status, 0, 'add works';

( $status, $out ) = jobq( 'list' );
like $out, qr/"id":"a"/, 'list shows the job';

( $status, $out ) = jobq( 'done', 'a' );
is $status, 0, 'done works';

( $status, $out ) = jobq( 'list' );
like $out, qr/"state":"done"/, 'state is updated';

done_testing;
