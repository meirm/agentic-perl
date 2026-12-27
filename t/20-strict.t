use strict;
use warnings;
use Test2::V0;

use lib 'lib';
use File::Temp qw(tempdir);
use File::Spec;
use Cwd qw(abs_path);
use Agentic::Capability;

# This test file deliberately does not `use Agentic::Strict` at file level:
# it spawns child processes, which the strict profile forbids. The behaviour is
# exercised by compiling small programs in a child perl instead.

my $dir = tempdir( CLEANUP => 1 );

sub write_program {
    my ( $name, $source ) = @_;
    my $path = File::Spec->catfile( $dir, $name );
    open my $fh, '>', $path or die "cannot write $path: $!";
    print {$fh} "use lib 'lib';\n$source\n";
    close $fh;
    return $path;
}

my $cap = Agentic::Capability->new( profile => 'workspace', root => abs_path('.') );

sub run_perl {
    my $path = shift;
    my $out  = $cap->run_capture( $^X, [$path] );
    return ( $cap->last_status, $out );
}

subtest 'use Agentic::Strict enables the standard pragma pile' => sub {
    my $path = write_program( 'good.pl', <<'PERL' );
use Agentic::Strict;

sub greet ($name) { return "hello $name" }

my @list = map { $_ * 2 } 1 .. 3;
print greet('world'), ' ', join( ',', @list ), "\n";
PERL

    my ( $status, $out ) = run_perl($path);
    is $status, 0, 'program compiles and runs';
    is $out, "hello world 2,4,6\n", 'signatures are enabled and code runs';
};

subtest 'static pre-flight rejects forbidden constructs at compile time' => sub {
    my $path = write_program( 'bad_backtick.pl', <<'PERL' );
use Agentic::Strict;
my @out = `echo hi`;
print "never\n";
PERL

    my ( $status, $out ) = run_perl($path);
    isnt $status, 0, 'compilation fails';
    like $out, qr/Agentic::Strict denied compilation/, 'error names the pragma';
    like $out, qr/\[backtick\].*Agentic::Capability->run_capture/s, 'error names the fix';
    unlike $out, qr/never/, 'program did not run';
};

subtest 'static pre-flight can be disabled per file' => sub {
    my $path = write_program( 'bad_allowed.pl', <<'PERL' );
use Agentic::Strict '-static' => 0;
my @out = `echo hi`;
print $out[0];
PERL

    my ( $status, $out ) = run_perl($path);
    is $status, 0, 'program runs when the pre-flight is disabled';
    is $out, "hi\n", 'and produces output';
};

subtest 'process gate requires an active capability' => sub {
    my $path = write_program( 'gate.pl', <<'PERL' );
use Agentic::Strict 'gate', '-static' => 0;
use Agentic::Capability;

my $run = \&CORE::GLOBAL::system;

eval { $run->( 'echo', 'no capability' ) };
print "no_capability: $@";

my $cap = Agentic::Capability->new( profile => 'workspace', root => $ARGV[0] );
$cap->grant( exec => ['echo'] );

my $rc = eval { $cap->with( sub { $run->( 'echo', 'with capability' ) } ) };
print "allowed_rc: ", ( defined $rc ? $rc : "died" ), "\n";

eval { $cap->with( sub { $run->('echo hello') } ) };
print "shell_string: $@";

eval { $cap->with( sub { $run->( 'rm', '-rf', '/tmp/whatever' ) } ) };
print "denied_command: $@";
PERL

    my ( $status, $out ) = run_perl($path);
    is $status, 0, 'gate test program ran';

    like $out, qr/no_capability: Agentic::Strict: no_capability: system\(\) called with no active capability/,
        'system without capability is refused';
    like $out, qr/allowed_rc: 0/, 'allowlisted command runs under a capability';
    like $out, qr/shell_string: .*shell_string: system\(\) called with a single string argument/,
        'single-string (shell) call is refused';
    like $out, qr/denied_command: Agentic::Capability: DENIED exec of 'rm -rf \/tmp\/whatever'/,
        'command outside the allowlist is refused';
};

subtest 'gate can be switched off in scope' => sub {
    my $path = write_program( 'nogate.pl', <<'PERL' );
use Agentic::Strict 'gate', '-static' => 0;
no Agentic::Strict 'gate';
my $run = \&CORE::GLOBAL::system;
print "gate_off: ", ( $run->( 'echo', 'ran' ) ? 'failed' : 'ran' ), "\n";
PERL

    my ( $status, $out ) = run_perl($path);
    is $status, 0, 'program ran';
    like $out, qr/gate_off: ran/, 'system works again when the gate is disabled';
};

done_testing;
