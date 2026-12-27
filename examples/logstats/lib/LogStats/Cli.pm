package LogStats::Cli;
use Agentic::Strict;
use Agentic::Contract;
use Agentic::Capability;
use JSON::PP ();
use LogStats::AccessLog;
use LogStats::Aggregate;
use Types::Standard qw(Str Int Optional);

our $VERSION = '0.01';

fun run => (
    named   => { root => Str, file => Str, out => Optional[Str] },
    returns => Int,
    code    => sub ($args) {
        my $cap = Agentic::Capability->new( profile => 'workspace', root => $args->{root} );
        my $content = $cap->read_file( $args->{file} );
        my $records = LogStats::AccessLog::parse_log($content);
        my $summary = LogStats::Aggregate::summarise($records);
        my $json    = JSON::PP->new->canonical(1)->pretty(1)->encode($summary);

        if ( defined $args->{out} ) {
            $cap->write_file( $args->{out}, $json );
        }
        else {
            print $json;
        }

        return 0;
    },
);

1;
