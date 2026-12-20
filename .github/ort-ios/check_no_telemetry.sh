#!/bin/bash
# Usage: check_no_telemetry.sh <dir containing onnxruntime.xcframework> <xcframework_info.json or "-"> <expect_xnnpack: true|false> [max_minos]
# Fails (exit 1) if any telemetry trace exists in any slice binary.
set -u
ROOT="$1"; INFO="$2"; XNN="$3"; MAXMIN="${4:-16.0}"
fail=0
XC="$ROOT/onnxruntime.xcframework"
[ -d "$XC" ] || { echo "missing $XC"; exit 1; }

FORBID_CI=(events.data.microsoft OneCollector TelemetryInitializer mobile.events NSURLSession SCNetworkReachability)
FORBID_CS=("MAT::")
# the 1DS telemetry SDK name as a whole word (a plain substring match also hits symbols such as ...Pool1DSliding...)
FORBID_WORD=("1DS")
INFO_ONLY=(ORT_DISABLE_TELEMETRY)

n=0
for bin in "$XC"/*/onnxruntime.framework/onnxruntime; do
  [ -f "$bin" ] || continue
  n=$((n+1))
  slice="$(basename "$(dirname "$(dirname "$bin")")")"
  echo "== slice $slice ($(stat -f%z "$bin" 2>/dev/null || stat -c%s "$bin") bytes)"
  lipo -info "$bin" || true
  tmp="$(mktemp)"
  strings -a "$bin" > "$tmp"
  for pat in "${FORBID_CI[@]}"; do
    c=$(grep -ic -- "$pat" "$tmp" || true)
    echo "   forbidden(ci) $pat: $c"
    [ "$c" != "0" ] && { echo "::error::telemetry trace '$pat' in $slice"; grep -i -m3 -- "$pat" "$tmp"; fail=1; }
  done
  for pat in "${FORBID_CS[@]}"; do
    c=$(grep -c -F -- "$pat" "$tmp" || true)
    echo "   forbidden(cs) $pat: $c"
    [ "$c" != "0" ] && { echo "::error::telemetry trace '$pat' in $slice"; grep -F -m3 -- "$pat" "$tmp"; fail=1; }
  done
  for pat in "${FORBID_WORD[@]}"; do
    c=$(grep -c -w -F -- "$pat" "$tmp" || true)
    echo "   forbidden(word) $pat: $c"
    [ "$c" != "0" ] && { echo "::error::telemetry trace '$pat' in $slice"; grep -w -F -m3 -- "$pat" "$tmp"; fail=1; }
  done
  for pat in "${INFO_ONLY[@]}"; do
    echo "   info $pat: $(grep -c -F -- "$pat" "$tmp" || true)"
  done
  # undefined symbols that only an HTTP/reachability client needs
  usyms="$(nm -u "$bin" 2>/dev/null | grep -E '_nw_|SCNetwork|NSURLSession|NSURLConnection|CFNetwork' || true)"
  if [ -n "$usyms" ]; then echo "::error::network symbols in $slice"; echo "$usyms" | head; fail=1; fi
  # positives
  c=$(grep -c -F CoreMLExecutionProvider "$tmp" || true)
  echo "   CoreMLExecutionProvider: $c"
  [ "$c" = "0" ] && { echo "::error::CoreML EP missing in $slice"; fail=1; }
  x=$(grep -c -F XnnpackExecutionProvider "$tmp" || true)
  echo "   XnnpackExecutionProvider: $x"
  if [ "$XNN" = "true" ] && [ "$x" = "0" ]; then echo "::error::XNNPACK missing in $slice"; fail=1; fi
  if [ "$XNN" = "false" ] && [ "$x" != "0" ]; then echo "::error::XNNPACK unexpectedly present in $slice"; fail=1; fi
  rm -f "$tmp"
  # deployment target of every object in the static library (otool reads archives, vtool does not)
  mins="$(otool -l "$bin" 2>/dev/null | awk '$1=="minos"{print $2}' | sort -u)"
  if [ -z "$mins" ]; then
    echo "   minos: not readable from the archive members"; otool -l "$bin" 2>&1 | head -12
  else
    echo "   minos: $(echo $mins)"
    for m in $mins; do
      top="$(printf '%s\n%s\n' "$m" "$MAXMIN" | sort -V | tail -1)"
      [ "$top" != "$MAXMIN" ] && { echo "::error::minos $m > $MAXMIN in $slice"; fail=1; }
    done
  fi
  plist="$(dirname "$bin")/Info.plist"
  mv_="$(plutil -extract MinimumOSVersion raw "$plist" 2>/dev/null || echo none)"
  echo "   Info.plist MinimumOSVersion: $mv_"
  [ "$mv_" != "$MAXMIN" ] && { echo "::error::plist MinimumOSVersion $mv_ != $MAXMIN"; fail=1; }
done
[ "$n" -ge 2 ] || { echo "::error::expected >= 2 slices, found $n"; fail=1; }

# frameworks that only a telemetry/network client would need
if [ "$INFO" != "-" ] && [ -f "$INFO" ]; then
  echo "== framework info"; cat "$INFO"
  c=$(grep -c "\"APPLE_DEPLOYMENT_TARGET\": \"$MAXMIN\"" "$INFO" || true)
  [ "$c" = "2" ] || { echo "::error::framework info does not say deployment target $MAXMIN for both sysroots"; fail=1; }
  if grep -E '"SYSTEM_FRAMEWORKS"' "$INFO" | grep -E 'Network|SystemConfiguration|CFNetwork' ; then
    echo "::error::network frameworks listed in framework info"; fail=1
  fi
fi
[ "$fail" = "0" ] && echo "TELEMETRY CHECK PASSED ($n slices)" || echo "TELEMETRY CHECK FAILED"
exit $fail
