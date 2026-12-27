#!/usr/bin/perl
use strict;
use warnings;
use FindBin ();
use lib "$FindBin::RealBin/../../lib";
use lib "$FindBin::RealBin/../tasks/lib";

use Agentic::Capability;
use Cwd qw(abs_path getcwd);
use File::Basename qw(dirname);
use File::Copy qw(copy);
use File::Find qw(find);
use File::Path qw(make_path remove_tree);
use File::Spec;
use Getopt::Long qw(GetOptions);
use JSON::PP ();
use Time::HiRes qw(time);

our $VERSION = '0.01';

my $BENCH   = abs_path("$FindBin::RealBin/..");
my $REPO    = abs_path("$BENCH/..");
my $TASKS   = "$BENCH/tasks";
my $PROMPTS = "$BENCH/harness/prompts";
my %TASK_SPEC = (
    '01-from-zero'       => { starter => 0, module => 'JobQ' },
    '02-modify-existing' => { starter => 1, module => 'JobQ' },
    '03-troubleshoot'    => { starter => 1, module => 'JobQ' },
);

my @tasks      = sort keys %TASK_SPEC;
my @conditions = qw(baseline conventions agentic);

my ( $want_tasks, $want_conditions, $runs, $model, $timeout, $out, $work, $fixture, $keep, $help );

GetOptions(
    'task=s@'      => \$want_tasks,
    'condition=s@' => \$want_conditions,
    'runs=i'       => \$runs,
    'model=s'      => \$model,
    'timeout=i'    => \$timeout,
    'out=s'        => \$out,
    'work=s'       => \$work,
    'fixture=s'    => \$fixture,
    'keep'         => \$keep,
    'help|h'       => \$help,
) or exit 2;

if ($help) {
    print <<"USAGE";
Usage: bench.pl [options]

Runs coding-agent trials for the jobq tasks under different conditions and
records what happened. Each record is one JSON line.

Options:
  --task NAME          task directory (repeatable): @tasks
  --condition NAME     baseline | conventions | agentic (repeatable)
  --runs N             runs per task/condition pair [default: 1]
  --model PATTERN      model passed to `pi --model` [default: pi's configured model]
  --timeout SECONDS    wall clock limit per agent run [default: 900]
  --out FILE           results file (JSON lines) [default: benchmarks/results/run-<stamp>.jsonl]
  --work DIR           workspace root [default: benchmarks/work]
  --fixture DIR        DRY RUN: copy this solution into the workspace instead of
                       invoking pi (used to validate the harness and to record
                       the reference solutions)
  --keep               keep the work directories after the run
  (raw Pi event streams are saved next to the results file in <out>.streams/)
  -h, --help           this message
USAGE
    exit 0;
}

@tasks      = @$want_tasks      if $want_tasks;
@conditions = @$want_conditions if $want_conditions;
$runs       //= 1;
$timeout    //= 900;
$work       //= "$BENCH/work";

my $stamp = localtime; $stamp =~ s/[^0-9]+/-/g;
$out //= "$BENCH/results/run-$stamp.jsonl";
make_path( dirname($out) );

for my $task (@tasks) {
    die "bench.pl: unknown task '$task'\n" unless $TASK_SPEC{$task};
}
for my $condition (@conditions) {
    die "bench.pl: unknown condition '$condition'\n"
        unless grep { $_ eq $condition } @conditions;
}

make_path($work);

my $stream_dir = "$out.streams";
$stream_dir =~ s/\.jsonl\.streams\.jsonl\z/.streams/;
$stream_dir =~ s/\.jsonl\z/.streams/;

my $json = JSON::PP->new->canonical->pretty;
my @records;

for my $task (@tasks) {
    for my $condition (@conditions) {
        for my $run ( 1 .. $runs ) {
            my $record = run_trial(
                task      => $task,
                condition => $condition,
                run       => $run,
                model     => $model,
                timeout   => $timeout,
                work      => $work,
                fixture   => $fixture,
                keep      => $keep,
                stream_dir => $stream_dir,
            );
            push @records, $record;

            open my $log, '>>', $out or die "cannot append to $out: $!";
            print {$log} JSON::PP->new->canonical->encode($record), "\n";
            close $log;

            printf "%s %-18s %-12s run %d  accept=%s  tokens=%d+%d  turns=%d  %.1fs\n",
                ( $record->{acceptance}{passed} ? 'PASS' : 'FAIL' ),
                $task, $condition, $run,
                ( $record->{acceptance}{passed} ? 'yes' : 'no' ),
                $record->{tokens}{input}, $record->{tokens}{output},
                $record->{turns}, $record->{wall_seconds};
        }
    }
}

print "\n== summary ==\n";
printf "%-18s %-12s %-6s %-9s %-9s %-7s %-7s\n",
    'task', 'condition', 'runs', 'accept%', 'tok(in)', 'turns', 'lines';
for my $task (@tasks) {
    for my $condition (@conditions) {
        my @rows = grep { $_->{task} eq $task && $_->{condition} eq $condition } @records;
        next unless @rows;
        my $passed = grep { $_->{acceptance}{passed} } @rows;
        my $tokens = 0; $tokens += $_->{tokens}{input} for @rows;
        my $turns  = 0; $turns  += $_->{turns}         for @rows;
        my $lines  = 0; $lines  += $_->{source}{lines} for @rows;
        printf "%-18s %-12s %-6d %-9s %-9d %-7d %-7d\n",
            $task, $condition, scalar @rows,
            sprintf( '%.0f%%', 100 * $passed / scalar @rows ),
            $tokens / scalar @rows,
            $turns / scalar @rows,
            $lines / scalar @rows;
    }
}

print "\nrecords: $out\n";

# ---------------------------------------------------------------------------

sub run_trial {
    my %opt = @_;
    my $task      = $opt{task};
    my $condition = $opt{condition};
    my $ws        = "$opt{work}/$task-$condition-$opt{run}";

    remove_tree($ws) if -d $ws;
    make_path($ws);

    prepare_workspace( $ws, $task, $condition, $opt{fixture} );

    my $cap = Agentic::Capability->new(
        profile => 'workspace',
        root    => $ws,
        grants  => {
            fs_read => [ $REPO, $ws ],
            exec    => [ 'pi', 'prove', 'perl' ],
        },
    );

    my ( $wall, $exit_code, $timed_out, $stream, $tokens, $turns, $tool_calls, $cost, $errors, $aborted )
        = $opt{fixture}
        ? ( 0, 0, 0, '', { input => 0, output => 0, cache_read => 0, cache_write => 0, total => 0 }, 0, 0, 0, 0, 0 )
        : invoke_agent( $cap, $ws, $task, $condition,
            { %opt, stream_dir => $opt{stream_dir} } );

    my $acceptance = run_acceptance( $cap, $ws, $task );
    my $policy     = $condition eq 'agentic' ? run_policy( $cap, $ws ) : { violations => undef };
    my $source     = measure_source($ws);

    unless ( $opt{keep} ) {
        remove_tree($ws);
    }

    return {
        timestamp    => scalar( gmtime() ) . 'Z',
        task         => $task,
        condition    => $condition,
        run          => $opt{run},
        model        => $opt{model} // 'pi-default',
        fixture      => $opt{fixture} // JSON::PP::null(),
        wall_seconds => sprintf( '%.1f', $wall ),
        exit_code    => $exit_code,
        timed_out    => $timed_out ? JSON::PP::true() : JSON::PP::false(),
        tokens       => $tokens,
        cost_usd     => $cost,
        turns        => $turns,
        tool_calls   => $tool_calls,
        stream_errors => $errors,
        aborted      => $aborted ? JSON::PP::true() : JSON::PP::false(),
        acceptance   => $acceptance,
        policy       => $policy,
        source       => $source,
        stream_bytes => length $stream,
    };
}

sub prepare_workspace {
    my ( $ws, $task, $condition, $fixture ) = @_;
    my $spec = $TASK_SPEC{$task};

    copy_tree( "$TASKS/$task/starter", $ws, skip_existing => 1 ) if $spec->{starter};
    copy_tree( $fixture, $ws, skip_existing => 0 ) if defined $fixture;

    if ( $condition eq 'agentic' ) {
        make_path( "$ws/bin", "$ws/lib", "$ws/policies" );
        copy_tree( "$REPO/lib/Agentic", "$ws/lib/Agentic" );
        copy( "$BENCH/harness/policies/jobq.json", "$ws/policies/jobq.json" ) or die $!;
        copy( "$REPO/bin/agentic-perl-lint", "$ws/bin/agentic-perl-lint" ) or die $!;
        copy( "$REPO/bin/agentic-check",     "$ws/bin/agentic-check" )     or die $!;
        chmod 0755, "$ws/bin/agentic-perl-lint", "$ws/bin/agentic-check";
        write_file( "$ws/WHY.md", read_file("$TASKS/$task/spec.md") );
        write_file( "$ws/HOW.md", read_file("$REPO/templates/app/HOW.md") );
    }

    return;
}

sub invoke_agent {
    my ( $cap, $ws, $task, $condition, $opt ) = @_;

    my @command = ( 'pi', '--print', '--mode', 'json', '--no-session' );
    push @command, '--model', $opt->{model} if $opt->{model};
    push @command, '--append-system-prompt', "$PROMPTS/$condition.md";

    if ( $condition eq 'agentic' ) {
        push @command, '--skill', "$REPO/skills/agentic-perl";
        push @command, '--skill', "$REPO/skills/perl-strict-conventions";
    }
    elsif ( $condition eq 'conventions' ) {
        push @command, '--skill', "$REPO/skills/perl-strict-conventions";
    }

    my $prompt = read_file("$TASKS/$task/spec.md");
    push @command, '--', $prompt;

    my $start = time();
    my ( $status, $stream, $timed_out ) = run_with_timeout( $cap, \@command, $opt->{timeout} );
    my $wall = time() - $start;

    my ( $tokens, $turns, $tool_calls, $cost, $errors, $aborted ) = parse_stream($stream);

    write_file( "$ws/agent-stream.jsonl", $stream );

    # Keep the raw event stream next to the results for later diagnosis.
    if ( defined $opt->{stream_dir} ) {
        make_path( $opt->{stream_dir} );
        write_file(
            "$opt->{stream_dir}/$task-$condition-$opt->{run}.stream.jsonl",
            $stream,
        );
    }

    return ( $wall, $status, $timed_out, $stream, $tokens, $turns, $tool_calls, $cost, $errors, $aborted );
}

sub run_with_timeout {
    my ( $cap, $command, $timeout ) = @_;

    pipe my $reader, my $writer or die "pipe failed: $!";
    my $pid = fork();
    die "fork failed: $!" unless defined $pid;

    if ( !$pid ) {
        close $reader;
        open STDOUT, '>&', $writer or exit 126;
        open STDERR, '>&', $writer or exit 126;
        close $writer;
        chdir $cap->root or exit 126;
        exec(@$command) or exit 127;
    }

    close $writer;
    my $stream = '';
    my $timed_out = 0;

    eval {
        local $SIG{ALRM} = sub { die "timeout\n" };
        alarm $timeout;
        local $/;
        $stream = <$reader>;
        alarm 0;
        1;
    } or do {
        alarm 0;
        $timed_out = 1;
        kill 'TERM', $pid;
        sleep 1;
        kill 'KILL', $pid;
        $stream //= '';
    };

    close $reader;
    waitpid $pid, 0;
    my $status = $? >> 8;

    return ( $status, $stream, $timed_out );
}

sub parse_stream {
    my $stream = shift;

    my %acc = (
        tokens  => { input => 0, output => 0, cache_read => 0, cache_write => 0, total => 0 },
        turns   => 0,
        tools   => 0,
        cost    => 0,
        errors  => 0,
        aborted => 0,
    );

    for my $event ( _stream_events($stream) ) {
        my $type = $event->{type} // '';
        $acc{turns}++ if $type eq 'turn_end';
        $acc{tools}++ if $type eq 'tool_execution_start';
        $acc{errors}++ if $type eq 'message_update' && _inner_type($event) eq 'error';
        $acc{aborted} = 1 if $type eq 'agent_settled' && $event->{aborted};
        _add_usage( \%acc, $event ) if $type eq 'message_end';
    }

    return (
        $acc{tokens}, $acc{turns}, $acc{tools},
        sprintf( '%.4f', $acc{cost} ), $acc{errors}, $acc{aborted},
    );
}

sub _stream_events {
    my $stream = shift;

    my @events;
    for my $line ( split /\n/, $stream ) {
        next unless length $line;
        my $event = eval { JSON::PP->new->decode($line) };
        push @events, $event if ref $event eq 'HASH';
    }
    return @events;
}

sub _inner_type {
    my $event = shift;
    my $inner = $event->{assistantMessageEvent} || {};
    return $inner->{type} // '';
}

sub _add_usage {
    my ( $acc, $event ) = @_;

    my $message = $event->{message} or return;
    return unless ( $message->{role} // '' ) eq 'assistant';
    my $usage = $message->{usage} or return;

    my $tokens = $acc->{tokens};
    $tokens->{input}       += $usage->{input}       // 0;
    $tokens->{output}      += $usage->{output}      // 0;
    $tokens->{cache_read}  += $usage->{cacheRead}   // 0;
    $tokens->{cache_write} += $usage->{cacheWrite}  // 0;
    $tokens->{total}       += $usage->{totalTokens} // 0;
    $acc->{cost}           += $usage->{cost}{total} // 0;

    return;
}

sub run_acceptance {
    my ( $cap, $ws, $task ) = @_;

    my $test = "$TASKS/$task/acceptance.t";
    my $prove_cap = Agentic::Capability->new(
        profile => 'workspace',
        root    => $ws,
        grants  => {
            fs_read => [ $REPO, $ws ],
            exec    => ['prove'],
        },
    );

    my $out = $prove_cap->run_capture(
        'prove',
        [ '-I', "$TASKS/lib", '-v', $test ],
        cwd => $ws,
    );

    my $status = $prove_cap->last_status;
    my $failed = () = $out =~ /^\s*not ok /mg;
    my $passed = () = $out =~ /^\s*ok /mg;

    return {
        passed  => ( $status == 0 ? JSON::PP::true() : JSON::PP::false() ),
        exit    => $status,
        ok      => $passed,
        not_ok  => $failed,
        output  => substr( $out, 0, 4000 ),
    };
}

sub run_policy {
    my ( $cap, $ws ) = @_;

    my $out = $cap->run_capture(
        'perl',
        [ '-Ilib', 'bin/agentic-perl-lint', '--policy', 'policies/jobq.json', '--json', '--quiet' ],
        cwd => $ws,
    );

    my $report = eval { JSON::PP->new->decode($out) };
    return {
        violations => ( ref $report eq 'HASH' && ref $report->{violations} eq 'ARRAY'
            ? scalar @{ $report->{violations} }
            : -1 ),
        output => substr( $out, 0, 2000 ),
    };
}

sub measure_source {
    my $ws = shift;

    my @files;
    find(
        {
            no_chdir => 1,
            wanted   => sub {
                my $file = $File::Find::name;
                return unless -f $file;
                my $rel = $file;
                $rel =~ s{^\Q$ws\E/}{};
                return if $rel =~ m{^(?:lib/Agentic|bin/agentic-perl-lint|bin/agentic-check|\.git|agent-stream)}; 
                return unless $rel =~ /\.(?:pm|pl|t)\z/ || $rel =~ m{^bin/};
                push @files, $rel;
            },
        },
        $ws,
    );

    my $lines = 0;
    my %deps;
    for my $rel ( sort @files ) {
        my $content = read_file("$ws/$rel");
        $lines += () = $content =~ /\n/g;
        for my $use ( $content =~ /^\s*use\s+([A-Za-z_][A-Za-z0-9_:]*)/mg ) {
            next if $use =~ /^(?:strict|warnings|utf8|feature|lib|v\d+|parent|base|overload)$/;
            $deps{$use}++;
        }
    }

    return {
        files => scalar @files,
        lines => $lines,
        deps  => scalar keys %deps,
    };
}

sub copy_tree {
    my ( $from, $to, %opt ) = @_;
    return unless -d $from;
    make_path($to);

    find(
        {
            no_chdir => 1,
            wanted   => sub {
                my $src = $File::Find::name;
                return if -d $src;
                my $rel = $src;
                $rel =~ s{^\Q$from\E/}{};
                my $dst = "$to/$rel";
                return if $opt{skip_existing} && -e $dst;
                make_path( dirname($dst) );
                copy( $src, $dst ) or die "copy $src -> $dst failed: $!";
                chmod 0755, $dst if -x $src;
            },
        },
        $from,
    );

    return;
}

sub read_file {
    my $path = shift;
    open my $fh, '<', $path or die "cannot read $path: $!";
    my $content = do { local $/; <$fh> };
    close $fh;
    return $content;
}

sub write_file {
    my ( $path, $content ) = @_;
    make_path( dirname($path) );
    open my $fh, '>', $path or die "cannot write $path: $!";
    print {$fh} $content;
    close $fh;
    return;
}
