package Bench::Acceptance;
use strict;
use warnings;

use Exporter 'import';
our @EXPORT = qw(run_cmd queue_files read_json);

use JSON::PP ();

# run_cmd( \@argv ) -> ( $status, $stdout, $stderr )
sub run_cmd {
    my ($argv) = @_;

    my $out_file = "/tmp/bench-out-$$-" . int( rand(1_000_000) );
    my $err_file = "/tmp/bench-err-$$-" . int( rand(1_000_000) );

    my $pid = fork();
    die "cannot fork: $!" unless defined $pid;

    if ( !$pid ) {
        open STDOUT, '>', $out_file or exit 126;
        open STDERR, '>', $err_file or exit 126;
        exec(@$argv) or exit 127;
    }

    waitpid $pid, 0;
    my $status = $? >> 8;

    my $stdout = _slurp($out_file);
    my $stderr = _slurp($err_file);
    unlink $out_file, $err_file;

    return ( $status, $stdout, $stderr );
}

sub _slurp {
    my $path = shift;
    open my $fh, '<', $path or return '';
    my $content = do { local $/; <$fh> };
    close $fh;
    return defined $content ? $content : '';
}

sub queue_files {
    my $dir = shift;
    return () unless -d $dir;
    opendir my $dh, $dir or return ();
    my @files = sort grep { /\.json\z/ && -f "$dir/$_" } readdir $dh;
    closedir $dh;
    return @files;
}

sub read_json {
    my $path = shift;
    open my $fh, '<', $path or die "cannot read $path: $!";
    my $raw = do { local $/; <$fh> };
    close $fh;
    return JSON::PP->new->decode($raw);
}

1;
