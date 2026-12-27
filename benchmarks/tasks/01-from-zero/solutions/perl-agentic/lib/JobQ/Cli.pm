package JobQ::Cli;
use Agentic::Strict;
use Agentic::Contract;
use JSON::PP ();
use JobQ::Store;
use Types::Standard qw(Str Int ArrayRef);

our $VERSION = '0.01';

sub parse_args {
    my ($argv) = @_;

    my %opt  = ( root => 'queue' );
    my @rest;
    my $i = 0;

    while ( $i < @$argv ) {
        my $arg = $argv->[$i];
        if ( $arg eq '--root' ) {
            die "jobq: --root needs a directory argument\n" unless defined $argv->[ $i + 1 ];
            $opt{root} = $argv->[ $i + 1 ];
            $i += 2;
            next;
        }
        push @rest, $arg;
        $i++;
    }

    my $command = shift @rest;
    die "jobq: usage: jobq [--root DIR] add <id> <payload> | list | done <id>\n"
        unless defined $command;

    return ( \%opt, $command, \@rest );
}

fun main => (
    args    => [ ArrayRef [Str] ],
    returns => Int,
    code    => sub ($argv) {
        my ( $opt, $command, $rest ) = parse_args($argv);
        my $store = JobQ::Store::open_store( { root => $opt->{root} } );
        my $json  = JSON::PP->new->canonical(1)->indent(0)->space_after(0);

        if ( $command eq 'add' ) {
            die "jobq: usage: jobq add <id> <payload>\n" unless @$rest == 2;
            JobQ::Store::add( $store, $rest->[0], $rest->[1] );
            return 0;
        }

        if ( $command eq 'list' ) {
            my $jobs = JobQ::Store::list($store);
            print $json->encode($jobs), "\n";
            return 0;
        }

        if ( $command eq 'done' ) {
            die "jobq: usage: jobq done <id>\n" unless @$rest == 1;
            JobQ::Store::mark_done( $store, $rest->[0] );
            return 0;
        }

        die "jobq: unknown command '$command'\n";
    },
);

1;
