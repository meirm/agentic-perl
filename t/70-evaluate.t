use strict;
use warnings;
use Test2::V0;

use lib 'lib';
use Cwd qw(abs_path getcwd);
use File::Temp qw(tempdir);
use File::Spec;
use JSON::PP ();
use Agentic::Capability;

my $repo = abs_path('.');
my $cap  = Agentic::Capability->new( profile => 'workspace', root => $repo );

sub evaluate {
    my (@args) = @_;
    my $out = $cap->run_capture( $^X, [ '-Ilib', 'bin/agentic-evaluate', @args ] );
    return ( $cap->last_status, $out );
}

my $dir = abs_path( tempdir( CLEANUP => 1 ) );

sub write_file {
    my ( $path, $content ) = @_;
    open my $fh, '>', $path or die "cannot write $path: $!";
    print {$fh} $content;
    close $fh;
    return;
}

# a small candidate: one clean module, one module with a banned construct and
# a long subroutine
mkdir "$dir/lib";
write_file( "$dir/lib/Clean.pm", "package Clean;\nuse strict;\nuse warnings;\nsub one { return 1 }\n1;\n" );
write_file( "$dir/lib/Bad.pm", "package Bad;\nuse strict;\nuse warnings;\n"
        . "sub big {\n" . ( "    my \$x = 1;\n" x 70 ) . "}\nsub shell { return `ls` }\n1;\n" );

subtest 'json report' => sub {
    my ( $status, $out ) = evaluate( '--json', $dir );
    is $status, 0, 'exit status is 0';

    my $r = eval { JSON::PP->new->decode($out) };
    is ref $r, 'HASH', 'output is JSON' or diag $out;

    is $r->{files}, 2, 'two perl files found';
    like $r->{lines}, qr/^\d+$/, 'lines counted';
    is $r->{subs}, 3, 'three subroutines counted (two sub, one in the long one)';
    is $r->{violations}{backtick}, 1, 'the backtick is reported';
    is $r->{worst_subs}[0]{name}, 'big', 'the long subroutine is listed';
    ok $r->{worst_subs}[0]{lines} > 60, 'with its line count';
    like $r->{verdict}, qr/blocked/, 'a repo with banned constructs is blocked';
};

subtest 'text report' => sub {
    my ( $status, $out ) = evaluate($dir);
    is $status, 0, 'exit status is 0';
    like $out, qr/^repository\s+/m,    'names the repository';
    like $out, qr/^verdict\s+blocked/m, 'shows the verdict';
    like $out, qr/backtick\s+1/,       'lists the construct violations by rule';
    like $out, qr/-> start with a policy that only enforces what passes/, 'suggests the ratchet';
};

subtest 'a clean repository is a candidate' => sub {
    my $clean = abs_path( tempdir( CLEANUP => 1 ) );
    mkdir "$clean/lib";
    write_file( "$clean/lib/A.pm", "package A;\nuse strict;\nuse warnings;\nsub a { 1 }\n1;\n" );
    write_file( "$clean/lib/B.pm", "package B;\nuse strict;\nuse warnings;\nsub b { 2 }\n1;\n" );
    write_file( "$clean/lib/C.pm", "package C;\nuse strict;\nuse warnings;\nsub c { 3 }\n1;\n" );

    my ( $status, $out ) = evaluate( '--json', $clean );
    is $status, 0, 'exit status is 0';
    my $r = JSON::PP->new->decode($out);
    is $r->{violations_total}, 0, 'no construct violations';
    like $r->{verdict}, qr/candidate/, 'verdict says candidate';
};

subtest 'errors' => sub {
    my ( $status, $out ) = evaluate('/no/such/directory');
    isnt $status, 0, 'a missing directory is an error';
};

subtest 'contract-defined subs are counted' => sub {
    my $modern = abs_path( tempdir( CLEANUP => 1 ) );
    mkdir "$modern/lib";
    write_file( "$modern/lib/Modern.pm", "package Modern;\nuse strict;\nuse warnings;\n"
            . "sub plain { 1 }\n" );

    my ( $status, $out ) = evaluate( '--json', $modern );
    my $r = JSON::PP->new->decode($out);
    is $r->{subs}, 1, 'a plain sub is counted';
};

done_testing;
