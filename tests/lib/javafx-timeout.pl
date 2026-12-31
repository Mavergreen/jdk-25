#!/usr/bin/perl
# platform: macOS-only -- bound a probe on Mavericks without timeout(1)
# usage: /usr/bin/perl tests/lib/javafx-timeout.pl SECONDS COMMAND ...
use strict;
use warnings;

my $seconds = shift;
die "expected seconds and command\n" unless @ARGV && $seconds =~ /^\d+$/;
if (!$seconds) { exec @ARGV or die $! } # Interactive VoiceOver fixture.
my $pid = fork();
die $! unless defined $pid;
if (!$pid) { exec @ARGV or die $! }
my $stop = sub {
    my ($reason) = @_;
    kill 9, $pid;
    waitpid($pid, 0);
    warn "$reason after at most $seconds seconds\n";
    exit 124;
};
$SIG{$_} = $stop for qw(ALRM HUP INT TERM);
alarm $seconds;
waitpid($pid, 0) == $pid or die $!;
my $status = $?;
alarm 0;
exit(($status & 127) ? 128 + ($status & 127) : $status >> 8);
