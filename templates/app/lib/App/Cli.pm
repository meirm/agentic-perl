package App::Cli;
use Agentic::Strict;
use Agentic::Contract;
use Agentic::Capability;
use App::Domain;
use Types::Standard qw(Str Int Optional);

our $VERSION = '0.01';

# Orchestration: owns the capability, calls domain functions, returns a status.
fun run => (
    named   => { root => Str, name => Str, out => Optional[Str] },
    returns => Int,
    code    => sub ($args) {
        my $cap     = Agentic::Capability->new( profile => 'workspace', root => $args->{root} );
        my $message = App::Domain::greeting( $args->{name} );

        if ( defined $args->{out} ) {
            $cap->write_file( $args->{out}, "$message\n" );
        }
        else {
            print "$message\n";
        }

        return 0;
    },
);

1;
