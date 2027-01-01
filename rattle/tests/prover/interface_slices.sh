#!/bin/bash
# Copyright 2026 Anthropic PBC
# SPDX-License-Identifier: Apache-2.0

# A slice reference in a signature is core's `ref_slice` lang item. Given core's interface,
# the interface step elaborates it and a dependent reads the result; without core, the error
# says to pass that interface, and a slice-free crate still needs nothing.
source "$(dirname "$0")/steps.sh"
library=core

# No step here may hang the test.
printf '#!/bin/bash\nexec timeout 120 %q "$@"\n' "$RATTLE" > "$work/rattle"
chmod +x "$work/rattle"
RATTLE=$work/rattle

core=$(dirname "$0")/../../library/core
step interface core "$core/src/lib.rt"
step codegen-interface core "$core/src/lib.rt"

cat > "$work/lib.rt" << 'END'
#![targets("x86_64-linux")]
pub fn f(xs: &[u32]) -> u32 { *xs.first().unwrap_or(&0) }
pub fn g<'a>(xs: &'a [u8]) -> &'a [u8] { xs }
pub fn m(xs: &mut [u32]) {}
pub fn plain() -> u32 { 7 }
END

# The library root, with the codegen interface that a dependent's code needs too.
step interface lib --interface "$work/core.interface" \
  --codegen-interface "$work/core.codegen-interface" \
  --codegen-output "$work/lib.rtc" "$work/lib.rt"
[ -s "$work/lib.interface" ] && [ -s "$work/lib.rtc" ]

# The program root, as a dependent of both.
cat > "$work/app.rt" << 'END'
#![targets("x86_64-linux")]
pub fn use_it(xs: &[u32]) -> u32 { lib::f(xs) }
pub fn bytes<'a>(xs: &'a [u8]) -> &'a [u8] { lib::g(xs) }
pub fn plain() -> u32 { lib::plain() }
END
step interface app --interface "$work/core.interface" --interface "$work/lib.interface" \
  "$work/app.rt"
[ -s "$work/app.interface" ]

# Naming core in `--library-crates` does not give the step core's items.
if ! fails step interface lib "$work/lib.rt"; then
  echo "expected the interface step without core to fail"
  exit 1
fi
grep -qF 'needs the lang item `ref_slice`' "$work/errors"
grep -qF 'pass the interface of the library crate that defines it with `--interface`' \
  "$work/errors"

# A slice-free crate is unchanged: it needs no core at all.
echo '#![targets("x86_64-linux")] pub fn plain() -> u32 { 7 }' > "$work/plain.rt"
step interface plain "$work/plain.rt"
[ -s "$work/plain.interface" ]
