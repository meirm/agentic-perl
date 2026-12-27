package LogStats::AccessLog;
use Agentic::Strict;
use Agentic::Contract;
use Types::Standard qw(Str Int HashRef ArrayRef);

our $VERSION = '0.01';

fun parse_line => (
    args    => [Str],
    returns => HashRef,
    code    => sub ($line) {
        my ( $ip, $stamp, $method, $path, $status, $bytes )
            = $line =~ /\A(\S+) \S+ \S+ \[([^\]]+)\] "(\S+) (\S+) [^"]*" (\d{3}) (\S+)\z/
            or die "unparseable log line\n";

        return {
            ip     => $ip,
            stamp  => $stamp,
            method => $method,
            path   => $path,
            status => $status + 0,
            bytes  => ( $bytes eq '-' ? 0 : $bytes + 0 ),
        };
    },
);

fun parse_log => (
    args    => [Str],
    returns => ArrayRef,
    code    => sub ($content) {
        my @lines   = split /\n/, $content;
        my @records;
        my $number = 0;

        for my $line (@lines) {
            $number++;
            next if $line =~ /^\s*$/;
            my $record = eval { parse_line($line) };
            die "line $number: $@" unless $record;
            push @records, $record;
        }

        return \@records;
    },
);

1;
