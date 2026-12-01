#!/usr/bin/perl
# Recolor all foreground colors in an ANSI stream to one color.
use strict;
use warnings;

my $color = $ARGV[0] // 117;
my $target = "\x1b[38;5;${color}m";

$| = 1;
binmode STDIN;
binmode STDOUT;

my $pending = '';
my $chunk;
while (sysread(STDIN, $chunk, 4096)) {
    my $buf = $pending . $chunk;
    $pending = '';

    if ($buf =~ /(\x1b(?:\[[0-9;]*)?)\z/) {
        $pending = $1;
        $buf = substr($buf, 0, length($buf) - length($pending));
    }

    $buf =~ s/\x1b\[(?:38;5;\d+|38;2;\d+;\d+;\d+|3[0-7]|9[0-7])m/$target/g;
    syswrite(STDOUT, $buf);
}
syswrite(STDOUT, $pending) if length $pending;
