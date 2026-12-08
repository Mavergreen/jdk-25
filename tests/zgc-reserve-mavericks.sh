#!/bin/sh
# platform: macOS-only -- runs only on Mac OS X 10.9, whose mmap ignores a hint in the first free hole
# usage: JDK_HOME=<dir> [ZGC_STARTS=400] [ZGC_CONC=8] sh tests/zgc-reserve-mavericks.sh
#   Starts JDK_HOME's java with -XX:+UseZGC -Xmx128M -Xshare:off ZGC_STARTS times, ZGC_CONC at a time, and fails
#   if any start fails, naming the first failure's output: without patches/0028, about 1 start in a
#   few hundred on a loaded 10.9 dies with "Failed to reserve 128M address space for Java heap",
#   because XNU 10.9's mmap ignores ZGC's hint when it lies in the address space's first free hole
#   and ZGC takes no other address (PORT.md ruling R68). -Xshare:off leaves out the CDS archive,
#   whose mapping near 30 GB usually ends that hole below ZGC's 4 TB hint and hides the bug; without
#   it, unpatched, about 1 start in 150 fails, so 400 starts catch it nearly every run. Exit 0 when every
#   start succeeds, 1 when one fails, 2 on bad usage, 77 off Mac OS X 10.9 or with JDK_HOME unset.
set -eu
if [ -z "${JDK_HOME:-}" ]; then echo "SKIP zgc-reserve-mavericks: JDK_HOME is unset"; exit 77; fi
if [ "$(uname -s)" != Darwin ] || [ "$(uname -r | cut -d. -f1)" != 13 ]; then
  echo "SKIP zgc-reserve-mavericks: this is not Mac OS X 10.9"; exit 77
fi
n="${ZGC_STARTS:-400}"; conc="${ZGC_CONC:-8}"
case "$n$conc" in *[!0-9]*|'') echo "usage: ZGC_STARTS and ZGC_CONC are counts" >&2; exit 2 ;; esac
[ -x "$JDK_HOME/bin/java" ] || { echo "zgc-reserve-mavericks: no $JDK_HOME/bin/java" >&2; exit 2; }
work="$(mktemp -d "${TMPDIR:-/tmp}/zgc-reserve.XXXXXX")"
trap 'rm -rf "$work"' EXIT
# platform: concurrency loads the box the way jtreg -conc does in vm-test, where the failure was seen
w=0
while [ "$w" -lt "$conc" ]; do
  w=$((w + 1))
  (
    i=0
    while [ "$i" -lt $(( (n + conc - 1) / conc )) ]; do
      i=$((i + 1))
      "$JDK_HOME/bin/java" -XX:+UseZGC -Xmx128M ${ZGC_JAVA_OPTS--Xshare:off} -version > "$work/out.$w" 2>&1 \
        || { cp "$work/out.$w" "$work/fail.$w.$i"; }
    done
  ) &
done
wait
f="$(find "$work" -name 'fail.*' | wc -l | tr -d ' ')"
total=$(( conc * ((n + conc - 1) / conc) ))
if [ "$f" -ne 0 ]; then
  echo "FAIL zgc-reserve-mavericks: $f of $total ZGC starts failed; the first said:" >&2
  sed 's/^/  /' "$(find "$work" -name 'fail.*' | head -1)" >&2
  exit 1
fi
echo "PASS: zgc-reserve-mavericks ($total ZGC starts, $conc at a time)"
