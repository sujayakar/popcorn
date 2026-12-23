# Turns what is about the first core into the same about the second: its memory is 8 MiB further on, and its ports are
# the other ones in `session/src/Ports.antt`. `copy.bzl` runs this over each file.

sub moved {
    my ($digits) = @_;
    my $value = hex($digits =~ tr/_//dr);
    return "0x$digits" if $value < 0x100000 || $value > 0x800000;
    my $moved = sprintf("%x", $value + 0x800000);
    if ($digits =~ /_/) { 1 while $moved =~ s/([0-9a-f])([0-9a-f]{4})(?![0-9a-f])/$1_$2/ }
    return "0x$moved";
}

s/\b0x([0-9a-fA-F_]+)\b/moved($1)/ge;

# The kernel has the ports of its line as numbers, and the start code those that say that it is done.
s/\b0x3f([89a-d])\b/0x2f$1/g;
s/\b0xf([45])\b/0xe$1/gi;
s/\bfirst_core\b/second_core/g;

# Both have names of their own, so that a proof can speak of both.
s/\bMicrokernel\b/Microkernel2/g;
s/\bRattle\.(stubs|boot_image|linked|running|building)\b/Rattle.${1}2/g;
s/\b(stubs|boot_image|building|running|linked)::/${1}2::/g if $ARGV =~ /\.rt$/;
