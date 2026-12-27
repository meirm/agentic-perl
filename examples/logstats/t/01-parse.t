use Agentic::Strict;
use Test2::V0;
use lib 'lib';
use LogStats::AccessLog;
use LogStats::Aggregate;

my $line = '10.0.0.1 - - [27/Dec/2026:10:00:01 +0000] "GET /index.html HTTP/1.1" 200 1043';

subtest 'parse_line' => sub {
    my $record = LogStats::AccessLog::parse_line($line);
    is $record->{ip},     '10.0.0.1',   'ip';
    is $record->{method}, 'GET',        'method';
    is $record->{path},   '/index.html','path';
    is $record->{status}, 200,          'status is numeric';
    is $record->{bytes},  1043,         'bytes is numeric';

    my $dash = LogStats::AccessLog::parse_line(
        '10.0.0.9 - - [27/Dec/2026:10:00:01 +0000] "GET /x HTTP/1.1" 204 -' );
    is $dash->{bytes}, 0, 'a dash byte count is zero';

    like dies { LogStats::AccessLog::parse_line('this is not a log line') },
        qr/unparseable log line/, 'malformed line dies';

    my $type_error = dies { LogStats::AccessLog::parse_line(undef) };
    is $type_error->function, 'parse_line', 'contract catches a bad argument type';
    is $type_error->expected, 'Str',        'and reports the expected type';
};

subtest 'parse_log' => sub {
    my $content = join "\n", $line, '', $line;
    is scalar @{ LogStats::AccessLog::parse_log($content) }, 2, 'blank lines are skipped';

    like dies { LogStats::AccessLog::parse_log("$line\nbroken\n") },
        qr/line 2: unparseable log line/, 'the failing line number is reported';
};

subtest 'summarise' => sub {
    my $records = LogStats::AccessLog::parse_log(
        join "\n",
        $line,
        '10.0.0.2 - - [27/Dec/2026:10:00:02 +0000] "GET /index.html HTTP/1.1" 200 100',
        '10.0.0.3 - - [27/Dec/2026:10:00:03 +0000] "POST /api HTTP/1.1" 500 64',
    );

    my $summary = LogStats::Aggregate::summarise($records);
    is $summary->{total}, 3,    'total requests';
    is $summary->{bytes}, 1207, 'total bytes';
    is $summary->{by_class}{'2xx'}, 2, 'status classes counted';
    is $summary->{by_class}{'5xx'}, 1, 'status classes counted';
    is $summary->{top_paths}[0]{path}, '/index.html', 'top path first';
    is $summary->{top_paths}[0]{requests}, 2, 'top path count';

    my $type_error = dies { LogStats::Aggregate::summarise('not an arrayref') };
    is $type_error->function, 'summarise', 'contract rejects a wrong argument type';
};

done_testing;
