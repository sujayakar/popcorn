# Turns what is about the first core's stub into the same about that of the core `CORE`, whose memory is that many times
# 8 MiB further on. `copy.bzl` runs this over each file.

sub moved {
    my ($digits) = @_;
    my $plain = $digits =~ tr/_//dr;
    return "0x$digits" if length($plain) > 8;
    my $value = hex($plain);
    return "0x$digits" if $value < 0x100000 || $value > 0x800000;
    my $moved = sprintf("%x", $value + $ENV{CORE} * 0x800000);
    if ($digits =~ /_/) { 1 while $moved =~ s/([0-9a-f])([0-9a-f]{4})(?![0-9a-f])/$1_$2/ }
    return "0x$moved";
}

# The first core does some things for the others. No copy speaks of those, nor of the files that are only about them.
$only_first = 1 if /^ *-- Only the first core does this:$/;
$only_first = 0 if /^ *-- Each core does this:$/;
$_ = "" if $only_first || /^(from|use) [A-Za-z.]*\.($ENV{LEFT_OUT})\b/ || /^pub mod ($ENV{LEFT_OUT})$/;
$only_first = 0 if eof;

s/\b0x([0-9a-fA-F_]+)\b/moved($1)/ge;
s/^its_core = 0$/its_core = $ENV{CORE}/;

# They have names of their own, so that a proof can speak of all.
s/\b(Microkernel|StubMeets)\b/$1 . ($ENV{CORE} + 1)/ge;
