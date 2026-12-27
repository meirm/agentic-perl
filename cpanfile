# Runtime
requires 'perl', '5.034';
requires 'PPI', '1.270';
requires 'Type::Tiny', '1.000';
requires 'Types::Standard', '1.000';
requires 'JSON::PP';

# Test suite
on test => sub {
    requires 'Test2::V0';
};

# Optional, complementary tooling (not required by the modules):
#   Perl::Critic   programmable coding policies
#   Perl::Tidy     canonical formatting
#   Devel::Cover   coverage
