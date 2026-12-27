use strict;
use warnings;
use Test2::V0;

use lib 'lib';

ok( eval { require Agentic::Strict; 1 },       'loaded Agentic::Strict' )       or diag $@;
ok( eval { require Agentic::Contract; 1 },     'loaded Agentic::Contract' )     or diag $@;
ok( eval { require Agentic::Capability; 1 },   'loaded Agentic::Capability' )   or diag $@;
ok( eval { require Agentic::Architecture; 1 }, 'loaded Agentic::Architecture' ) or diag $@;

ok( $Agentic::Strict::VERSION,       'Agentic::Strict has a version' );
ok( $Agentic::Contract::VERSION,     'Agentic::Contract has a version' );
ok( $Agentic::Capability::VERSION,   'Agentic::Capability has a version' );
ok( $Agentic::Architecture::VERSION, 'Agentic::Architecture has a version' );

my $rules = Agentic::Architecture->default_rules;
ok( $rules->{string_eval}, 'default rules forbid string eval' );
ok( $rules->{backtick},    'default rules forbid backticks' );
ok( $rules->{system_exec}, 'default rules forbid system()' );

done_testing;
