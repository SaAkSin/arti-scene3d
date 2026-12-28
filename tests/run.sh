#!/bin/sh
# Builds and runs the tests. They need no screen, and look at pictures only when there is
# the library OSMesa (libosmesa6 on Ubuntu).
# Set ARTI_STUDIO to the sources of Arti Studio if they are not next to this folder, FPC to
# the compiler, and FPCFLAGS to extra options for it.
set -e
cd "$(dirname "$0")/.."
ROOT=$PWD
STUDIO=${ARTI_STUDIO:-../arti-studio}
if [ ! -f "$STUDIO/scripts/fpc.sh" ]; then
  echo "Set ARTI_STUDIO to the sources of Arti Studio." >&2
  exit 2
fi
cd "$STUDIO"
. scripts/fpc.sh
OUT=$ROOT/build/tests
rm -rf "$OUT"
mkdir -p "$OUT/units" "$OUT/pictures"
for TEST in Scene3DTests SketchTests PartTests FileTests ModelerTests; do
  compile -dVCL_HEADLESS -gl -Cr -Co "-Fu$ROOT/src" "-FU$OUT/units" "-FE$OUT" \
    "$ROOT/tests/$TEST.dpr"
  "$OUT/$TEST" "$OUT/pictures"
done
