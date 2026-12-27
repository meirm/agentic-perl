use strict;
use warnings;
use Test2::V0;

use lib 'lib';
use File::Temp qw(tempdir);
use File::Spec;
use Cwd qw(getcwd);

use Agentic::Capability;

my $root = tempdir( CLEANUP => 1 );
$root = Cwd::abs_path($root);
mkdir "$root/in";
mkdir "$root/out";

sub write_raw {
    my ( $path, $content ) = @_;
    open my $fh, '>', $path or die "cannot write $path: $!";
    print {$fh} $content;
    close $fh;
    return $path;
}

write_raw( "$root/in/data.txt", "alpha\nbeta\n" );

subtest 'profile workspace' => sub {
    my $cap = Agentic::Capability->new( profile => 'workspace', root => $root );

    is $cap->profile, 'workspace', 'profile is recorded';
    is $cap->read_file('in/data.txt'), "alpha\nbeta\n", 'reads inside the root';
    is [ $cap->list_dir('in') ], ['data.txt'], 'lists a directory';
    ok $cap->path_exists('in/data.txt'), 'path_exists is true for existing files';

    $cap->write_file( 'out/new.txt', "written\n" );
    is $cap->read_file('out/new.txt'), "written\n", 'writes and reads back';
    $cap->append_file( 'out/new.txt', "more\n" );
    is $cap->read_file('out/new.txt'), "written\nmore\n", 'appends';

    opendir my $dh, "$root/out";
    my @entries = sort grep { $_ ne '.' && $_ ne '..' } readdir $dh;
    closedir $dh;
    is \@entries, [ 'new.txt' ], 'atomic write leaves no temporary file behind';

    $cap->mkpath('out/nested/deep');
    ok( -d "$root/out/nested/deep", 'mkpath creates directories' );

    $cap->rename_file( 'out/new.txt', 'out/renamed.txt' );
    ok( -f "$root/out/renamed.txt", 'rename works inside the root' );

    $cap->remove_file('out/renamed.txt');
    ok( !-e "$root/out/renamed.txt", 'remove_file deletes' );
};

subtest 'reads and writes outside the root are denied' => sub {
    my $cap = Agentic::Capability->new( profile => 'workspace', root => $root );

    my $err = dies { $cap->read_file('../outside.txt') };
    isa_ok $err, ['Agentic::Capability::Denied'];
    is $err->kind, 'fs_read', 'denial kind';
    like "$err", qr/DENIED fs_read of '.*outside\.txt': path is outside the readable roots/,
        'denial explains the reason';

    my $write = dies { $cap->write_file( '/etc/hosts', "nope\n" ) };
    is $write->kind, 'fs_write', 'write denial kind';

    my $escape = "$root/in/link-out";
    symlink( '/etc/passwd', $escape ) or die "symlink failed: $!";
    my $link_err = dies { $cap->read_file('in/link-out') };
    like "$link_err", qr/DENIED fs_read/, 'a symlink inside the root cannot escape it';
    unlink $escape;
};

subtest 'readonly profile refuses writes' => sub {
    my $cap = Agentic::Capability->new( profile => 'readonly', root => $root );
    is $cap->read_file('in/data.txt'), "alpha\nbeta\n", 'reads are still allowed';
    like dies { $cap->write_file( 'out/x.txt', 'x' ) }, qr/DENIED fs_write/, 'writes are denied';
    like dies { $cap->run( 'ls', [] ) },              qr/DENIED exec/,     'processes are denied';
};

subtest 'grants extend the allowlist' => sub {
    my $extra = tempdir( CLEANUP => 1 );
    my $cap   = Agentic::Capability->new( profile => 'readonly', root => $root );

    like dies { $cap->read_file("$extra/file.txt") }, qr/DENIED fs_read/, 'outside before grant';
    write_raw( "$extra/file.txt", "extra\n" );
    $cap->grant( fs_read => [$extra] );
    is $cap->read_file("$extra/file.txt"), "extra\n", 'readable after the grant';
};

subtest 'process execution' => sub {
    my $cap = Agentic::Capability->new( profile => 'workspace', root => $root );

    my $listing = $cap->run_capture( 'ls', ['in'] );
    is $listing, "data.txt\n", 'allowlisted command runs in the capability root';
    is $cap->last_status, 0, 'exit status is recorded';

    like dies { $cap->run( 'rm', [ '-rf', $root ] ) },
        qr/DENIED exec of 'rm -rf /, 'command outside the allowlist is denied';

    like dies { $cap->run( 'ls; rm -rf /', [] ) },
        qr/command must not contain shell metacharacters/, 'shell metacharacters are rejected';

    my $scoped = Agentic::Capability->new( profile => 'readonly', root => $root );
    $scoped->grant( exec => [ { cmd => 'ls', args => [qr/^in$/, qr/^\Q$root\E$/ ] } ] );
    ok defined $scoped->run_capture( 'ls', [ 'in', $root ] ), 'argument patterns that match are allowed';
    like dies { $scoped->run( 'ls', [ '-la' ] ) },
        qr/argument 1 .'-la'. is not allowed/, 'argument that does not match is denied';
    like dies { $scoped->run( 'ls', [ 'in', $root, 'extra' ] ) },
        qr/extra arguments are not allowed/, 'extra arguments are denied by default';
};

subtest 'network is denied by default' => sub {
    my $cap = Agentic::Capability->new( profile => 'workspace', root => $root );
    is $cap->net, 0, 'workspace profile has no network';
    like dies { $cap->check_net('example.com') }, qr/DENIED net/, 'network check denies';
};

subtest 'with() installs the current capability' => sub {
    my $cap = Agentic::Capability->new( profile => 'workspace', root => $root );

    ok( !defined Agentic::Capability->current, 'no current capability by default' );
    my $seen = $cap->with( sub { Agentic::Capability->current } );
    is $seen, $cap, 'current() returns the installed capability inside with()';
    ok( !defined Agentic::Capability->current, 'current() is restored afterwards' );
};

subtest 'trace records every decision' => sub {
    my $cap = Agentic::Capability->new( profile => 'workspace', root => $root, trace => 1 );
    $cap->read_file('in/data.txt');
    dies { $cap->read_file('/etc/passwd') };

    my @trace = $cap->trace;
    is scalar @trace, 2, 'one trace row per decision';
    is $trace[0]{action},  'fs_read', 'first row is the allowed read';
    is $trace[0]{allowed}, 1,         'allowed flag';
    is $trace[1]{allowed}, 0,         'denied flag';
};

done_testing;
