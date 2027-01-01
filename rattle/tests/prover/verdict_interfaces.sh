#!/bin/bash
# Copyright 2026 Anthropic PBC
# SPDX-License-Identifier: Apache-2.0

# A verdict links theorems, with each crate below the program first, as Bazel gives it. An
# interface given to it is checked against the one that a theorem records, its own crate's
# included, since a theorem records that without taking it as a dependency. A stale, missing
# or unrecorded interface is refused, not ignored.
source "$(dirname "$0")/steps.sh"
library=core

# No step here may hang the test.
printf '#!/bin/bash\nexec timeout 120 %q "$@"\n' "$RATTLE" > "$work/rattle"
chmod +x "$work/rattle"
RATTLE=$work/rattle

prove() {
  step "$@" "${logic[@]}" --checked-logic "$work/core.logic"
}

verdict() {
  prove verdict app --fuel 0 --no-fallback "$@"
}

# refused TEXT COMMAND...
refused() {
  fails "${@:2}" && grep -qF -- "$1" "$work/errors" ||
    { echo "expected an error with: $1"; cat "$work/errors"; exit 1; }
}

step logic core "${logic[@]}"

# A standalone slice-free crate, through every step by hand.
echo 'pub fn seven() -> u8 { 7 } fn main() -> u8 { seven() }' > "$work/app.rt"
prove contracts app "$work/app.rt"
step interface app --codegen-output "$work/app.rtc" "$work/app.rt"
step bodies app "$work/app.rt"
prove theorem app --contracts "$work/app.contracts" "$work/app.rt"

# As before, the theorem and its bodies alone get a verdict.
verdict --bodies "$work/app.bodies" "$work/app.theorem"

# Its own interface can be given to the verdict, with no contracts beside it, and the
# executable that comes out is the proved program.
verdict --interface "$work/app.interface" --codegen-interface "$work/app.rtc" \
  --bodies "$work/app.bodies" "$work/app.theorem"
status=0
"$work/app.verdict" || status=$?
[ $status = 7 ]

# The contracts can be given too, and are checked against the theorem that records them.
verdict --interface "$work/app.interface" --contracts "$work/app.contracts" \
  --bodies "$work/app.bodies" "$work/app.theorem"

# An interface made from other source is stale, whichever of the two it is.
echo 'pub fn eight() -> u8 { 8 } fn main() -> u8 { eight() }' > "$work/stale.rt"
step interface app --codegen-output "$work/stale.rtc" "$work/stale.rt"
mv "$work/app.interface" "$work/stale.interface"
refused "doesn't match the interface of \`app\`" \
  verdict --interface "$work/stale.interface" --contracts "$work/app.contracts" \
  "$work/app.theorem"
refused "doesn't match the interface of \`app\`" \
  verdict --codegen-interface "$work/stale.rtc" "$work/app.theorem"

# A missing interface, and one of a crate that no theorem records, are refused too.
refused "can't read" \
  verdict --interface "$work/no.interface" --contracts "$work/app.contracts" \
  "$work/app.theorem"
echo 'pub fn seven() -> u8 { 7 }' > "$work/lib.rt"
step interface lib --codegen-output "$work/lib.rtc" "$work/lib.rt"
prove contracts lib "$work/lib.rt"
refused "which no theorem given to this step records" \
  verdict --interface "$work/lib.interface" "$work/app.theorem"
refused "which no theorem given to this step records" \
  verdict --contracts "$work/lib.contracts" "$work/app.theorem"

# A theorem that was `--untracked` records no interface, so one given beside it can't be
# checked. Without it, the same verdict still passes.
step interface app --codegen-output "$work/app.rtc" "$work/app.rt"
prove theorem app --contracts "$work/app.contracts" --untracked "$work/app.rt"
mv "$work/app.theorem" "$work/app.untracked-theorem"
prove theorem app --contracts "$work/app.contracts" "$work/app.rt"
refused "made without \`--untracked\`" \
  verdict --interface "$work/app.interface" "$work/app.untracked-theorem"
verdict "$work/app.untracked-theorem"

# With a dependency, its theorem comes first. Its interface is then checked against what
# both theorems record, and leaving its theorem out still gets no verdict.
echo 'fn main() -> u8 { lib::seven() }' > "$work/app.rt"
prove contracts app --interface "$work/lib.interface" --contracts "$work/lib.contracts" \
  "$work/app.rt"
step interface app --interface "$work/lib.interface" \
  --codegen-interface "$work/lib.rtc" --codegen-output "$work/app.rtc" "$work/app.rt"
prove theorem lib --contracts "$work/lib.contracts" "$work/lib.rt"
prove theorem app --interface "$work/lib.interface" --contracts "$work/lib.contracts" \
  --contracts "$work/app.contracts" "$work/app.rt"
verdict --interface "$work/lib.interface" --interface "$work/app.interface" \
  "$work/lib.theorem" "$work/app.theorem"
refused "give the theorem of each crate below this one first" \
  verdict --interface "$work/app.interface" --contracts "$work/app.contracts" \
  "$work/app.theorem"
