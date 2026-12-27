package App::Domain;
use Agentic::Strict;
use Agentic::Contract;
use Types::Standard qw(Str Int);

our $VERSION = '0.01';

# Pure logic lives here: no filesystem, no processes, no capability object.
fun greeting => (
    args    => [Str],
    returns => Str,
    code    => sub ($name) {
        return "hello $name";
    },
);

1;
