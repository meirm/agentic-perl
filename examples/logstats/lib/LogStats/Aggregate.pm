package LogStats::Aggregate;
use Agentic::Strict;
use Agentic::Contract;
use Types::Standard qw(ArrayRef HashRef Int Num);

our $VERSION = '0.01';

sub _class_of {
    my ($status) = @_;
    my $hundreds = int( $status / 100 );
    return ( $hundreds >= 2 && $hundreds <= 5 ) ? "${hundreds}xx" : 'other';
}

fun summarise => (
    args    => [ ArrayRef [HashRef] ],
    returns => HashRef,
    code    => sub ($records) {
        my %by_class = map { $_ => 0 } qw(2xx 3xx 4xx 5xx other);
        my %by_path;
        my $bytes = 0;

        for my $record (@$records) {
            $bytes += $record->{bytes};
            $by_class{ _class_of( $record->{status} ) }++;
            $by_path{ $record->{path} }++;
        }

        return {
            total     => scalar @$records,
            bytes     => $bytes,
            by_class  => \%by_class,
            top_paths => _top_paths( \%by_path, 3 ),
        };
    },
);

sub _top_paths {
    my ( $counts, $limit ) = @_;

    my @sorted = sort { $counts->{$b} <=> $counts->{$a} || $a cmp $b } keys %$counts;
    splice @sorted, $limit if @sorted > $limit;

    return [ map { { path => $_, requests => $counts->{$_} } } @sorted ];
}

1;
