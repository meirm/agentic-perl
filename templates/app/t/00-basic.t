use Agentic::Strict;
use Test2::V0;
use lib 'lib';
use App::Domain;
use App::Cli;

is App::Domain::greeting('agent'), 'hello agent', 'domain function returns a greeting';

like dies { App::Domain::greeting(undef) },
    qr/Agentic::Contract: greeting: argument 1 must be Str/, 'contract rejects a bad argument';

my $error = dies { App::Cli::run( { root => '.', name => 'agent', out => '/etc/agentic-nope' } ) };
like "$error", qr/Agentic::Capability: DENIED fs_write/, 'writes outside the root are denied';

done_testing;
