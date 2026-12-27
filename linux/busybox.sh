#!/usr/bin/env bash
# Builds BusyBox with musl, from its unchanged source, for `run.sh shell`. What it makes goes to `linux/box`, which isn't
# in the repository. This needs `apt-get install musl-tools bzip2`, and Linux's headers, which come with gcc's libc.
set -euo pipefail
cd "$(dirname "$0")"

version=1.36.1
source=http://archive.ubuntu.com/ubuntu/pool/main/b/busybox/busybox_$version.orig.tar.bz2
sha256=b8cc24c9574d809e7279c3be349795c5d5ceb6fdf19ca709f80cde50e47de314

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -fsSL -o "$work/source.tar.bz2" "$source"
echo "$sha256  $work/source.tar.bz2" | sha256sum --check --quiet
tar -xf "$work/source.tar.bz2" -C "$work"
cd "$work/busybox-$version"

# musl's compiler doesn't look at Linux's own headers, which BusyBox needs some of.
mkdir headers
ln -s /usr/include/linux /usr/include/asm-generic /usr/include/mtd headers/
ln -s "/usr/include/$(uname -m)-linux-gnu/asm" headers/asm

# Everything that is on by default, but for what the box has no use for: `tc` doesn't build with newer headers, and the
# rest are for a network, users, modules and services, which there are none of.
make defconfig > /dev/null
off() { for it; do sed -i "s/^CONFIG_$it=y/# CONFIG_$it is not set/" .config; done; }
off TC $(sed -n '/^# Networking Utilities/,/^# Process Utilities/s/^CONFIG_\([A-Z0-9_]*\)=y/\1/p' .config)
off $(sed -n '/^# Login\/Password/,/^# Linux Ext2/s/^CONFIG_\([A-Z0-9_]*\)=y/\1/p' .config)
off $(sed -n '/^# Linux Module/,/^# Linux System/s/^CONFIG_\([A-Z0-9_]*\)=y/\1/p' .config)
off $(sed -n '/^# Mail Utilities/,/^# Networking/s/^CONFIG_\([A-Z0-9_]*\)=y/\1/p' .config)
off $(sed -n '/^# Print Utilities/,/^# Shells/s/^CONFIG_\([A-Z0-9_]*\)=y/\1/p' .config)
yes '' 2> /dev/null | make oldconfig > /dev/null || true

# It can run at any address, since the kernel has the one that programs usually get. BusyBox also links with the compiler
# what isn't a whole program yet, and that must not get the flag.
cat > cc <<C
#!/bin/sh
case " \$* " in *" -r "* | *" -c "* | *" -E "* | *" -S "*) exec musl-gcc -isystem $PWD/headers -fPIE "\$@" ;; esac
exec musl-gcc -isystem $PWD/headers -fPIE -static-pie "\$@"
C
chmod +x cc
make -j"$(nproc)" CC="$PWD/cc" busybox busybox.links > build.log 2>&1 || { tail -30 build.log; exit 1; }

cd - > /dev/null
rm -rf box
mkdir -p box/bin box/etc box/tmp
cp "$OLDPWD/busybox" box/bin/busybox
while read -r path; do ln -sf busybox "box/bin/$(basename "$path")"; done < "$OLDPWD/busybox.links"
cat > box/init <<'I'
#!/bin/sh
echo "BusyBox on popcorn. Nothing of this is proved."
export PS1='\w \$ '
exec sh -i
I
chmod +x box/init
ls -l box/bin/busybox
