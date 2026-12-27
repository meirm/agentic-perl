package JobQ::Store;
use Agentic::Strict;
use Agentic::Contract;
use Agentic::Capability;
use JSON::PP ();
use Types::Standard qw(Str Int Num HashRef ArrayRef InstanceOf Optional);

our $VERSION = '0.01';

fun open_store => (
    named   => { root => Str },
    returns => InstanceOf ['JobQ::Store'],
    code    => sub ($args) {
        my $cap = Agentic::Capability->new(
            profile     => 'workspace',
            root        => $args->{root},
            create_root => 1,
        );
        return bless { cap => $cap }, 'JobQ::Store';
    },
);

sub check_id {
    my ( $self, $id ) = @_;
    die "jobq: invalid id '$id' (allowed: letters, digits, dot, underscore, dash)\n"
        unless $id =~ /\A[A-Za-z0-9._-]+\z/ && $id !~ /\.\./;
    return $id;
}

fun add => (
    args    => [ InstanceOf ['JobQ::Store'], Str, Str ],
    returns => HashRef,
    code    => sub ($self, $id, $payload) {
        $self->check_id($id);
        my $name = "$id.json";

        die "jobq: job '$id' already exists\n" if $self->{cap}->path_exists($name);

        my $job = {
            id      => $id,
            payload => $payload,
            state   => 'pending',
            created => time,
        };

        $self->{cap}->write_file( $name, JSON::PP->new->canonical->encode($job) );
        return $job;
    },
);

fun all_jobs => (
    args    => [ InstanceOf ['JobQ::Store'] ],
    returns => ArrayRef [HashRef],
    code    => sub ($self) {
        my @jobs;
        for my $name ( $self->{cap}->list_dir('.') ) {
            next unless $name =~ /\.json\z/;
            my $raw = $self->{cap}->read_file($name);
            push @jobs, JSON::PP->new->decode($raw);
        }
        return [ sort { $a->{created} <=> $b->{created} || $a->{id} cmp $b->{id} } @jobs ];
    },
);

fun list => (
    args    => [ InstanceOf ['JobQ::Store'], Optional [Str] ],
    returns => ArrayRef [HashRef],
    code    => sub ( $self, $state ) {
        my $jobs = all_jobs($self);
        return $jobs unless defined $state;

        die "jobq: unknown state '$state' (allowed: pending, done)\n"
            unless $state =~ /\A(?:pending|done)\z/;

        return [ grep { $_->{state} eq $state } @$jobs ];
    },
);

fun stats => (
    args    => [ InstanceOf ['JobQ::Store'] ],
    returns => HashRef,
    code    => sub ($self) {
        my $jobs    = all_jobs($self);
        my @pending = grep { $_->{state} eq 'pending' } @$jobs;
        my @done    = grep { $_->{state} eq 'done' } @$jobs;

        my $oldest = @pending
            ? ( sort { $a <=> $b } map { $_->{created} } @pending )[0]
            : undef;

        return {
            total                      => scalar @$jobs,
            pending                    => scalar @pending,
            done                       => scalar @done,
            oldest_pending_age_seconds => ( defined $oldest ? time() - $oldest : undef ),
        };
    },
);

fun mark_done => (
    args    => [ InstanceOf ['JobQ::Store'], Str ],
    returns => HashRef,
    code    => sub ($self, $id) {
        $self->check_id($id);
        my $name = "$id.json";

        die "jobq: no such job '$id'\n" unless $self->{cap}->path_exists($name);

        my $job = JSON::PP->new->decode( $self->{cap}->read_file($name) );
        $job->{state} = 'done';
        $self->{cap}->write_file( $name, JSON::PP->new->canonical->encode($job) );

        return $job;
    },
);

1;
