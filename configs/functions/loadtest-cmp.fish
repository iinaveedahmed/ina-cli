# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function loadtest-cmp --description 'Load-test two curl commands sequentially and compare them side by side'
    argparse h/help c/concurrent= t/time= n/requests= m/max-time= ramp no-ramp -- $argv
    or return 2

    if set -q _flag_help
        echo "loadtest-cmp — stress two curl commands and compare them side by side"
        echo ""
        echo "Usage: loadtest-cmp [options]   # prompts for curl A then curl B"
        echo ""
        echo "Both requests are run with the SAME load profile, one after the other"
        echo "(sequentially, so each gets the machine to itself), then compared on"
        echo "throughput, latency and error rate."
        echo ""
        echo "Options (identical to loadtest, applied to both A and B):"
        echo "  -c, --concurrent N   concurrent virtual users        (default 10)"
        echo "  -t, --time DUR       duration per side, e.g. 30s 2m  (default 10s)"
        echo "  -n, --requests N     total requests per side; caps at --time"
        echo "      --ramp/--no-ramp ramp VUs vs constant (default ramp)"
        echo "  -m, --max-time DUR   response slower than this = fail (default 1s)"
        echo "  -h, --help           show this help"
        echo ""
        echo "Paste each curl (browser DevTools → Copy as cURL, or Postman), then"
        echo "press Enter on an empty line to finish that request."
        return 0
    end

    if not command -v k6 >/dev/null 2>&1
        echo "loadtest-cmp: k6 is not installed (try: paru -S k6-bin)" >&2
        return 127
    end

    # ---- resolve options (shared by both sides) ------------------------------
    set -l concurrent 10
    set -q _flag_concurrent; and set concurrent $_flag_concurrent
    set -l duration 10s
    set -q _flag_time; and set duration $_flag_time
    set -l maxtime 1s
    set -q _flag_max_time; and set maxtime $_flag_max_time
    set -l ramp 1
    set -q _flag_no_ramp; and set ramp 0

    if not string match -qr '^[0-9]+$' -- $concurrent; or test $concurrent -lt 1
        echo "loadtest-cmp: --concurrent must be a positive integer (got '$concurrent')" >&2
        return 2
    end

    set -l maxms
    if string match -qr '^[0-9]+ms$' -- $maxtime
        set maxms (string replace ms '' $maxtime)
    else if string match -qr '^[0-9]+s$' -- $maxtime
        set maxms (math (string replace s '' $maxtime) x 1000)
    else if string match -qr '^[0-9]+$' -- $maxtime
        set maxms $maxtime
    else
        echo "loadtest-cmp: --max-time must look like 500ms, 1s or 2s (got '$maxtime')" >&2
        return 2
    end

    # ---- build the shared k6 options -----------------------------------------
    set -l thresholds "\"http_req_duration\":[{\"threshold\":\"max<$maxms\",\"abortOnFail\":true}]"
    set -l scenario
    if set -q _flag_requests
        if not string match -qr '^[0-9]+$' -- $_flag_requests; or test $_flag_requests -lt 1
            echo "loadtest-cmp: --requests must be a positive integer (got '$_flag_requests')" >&2
            return 2
        end
        set scenario "\"executor\":\"shared-iterations\",\"vus\":$concurrent,\"iterations\":$_flag_requests,\"maxDuration\":\"$duration\""
    else if test $ramp -eq 1
        set -l secs (__loadtest_cmp_seconds $duration)
        if test -z "$secs"; or test $secs -lt 1
            echo "loadtest-cmp: --time must look like 30s, 2m or 1h (got '$duration')" >&2
            return 2
        end
        set -l up (math "max(1, round($secs x 0.15))")
        set -l down $up
        set -l hold (math "max(1, $secs - $up - $down)")
        set scenario "\"executor\":\"ramping-vus\",\"startVUs\":0,\"stages\":[{\"duration\":\"$up"s"\",\"target\":$concurrent},{\"duration\":\"$hold"s"\",\"target\":$concurrent},{\"duration\":\"$down"s"\",\"target\":0}]"
    else
        set scenario "\"executor\":\"constant-vus\",\"vus\":$concurrent,\"duration\":\"$duration\""
    end
    set -l options "{\"scenarios\":{\"load\":{$scenario}},\"thresholds\":{$thresholds}}"

    # ---- collect the two curls -----------------------------------------------
    set -l tmp (mktemp -d)
    set -l dirA $tmp/a
    set -l dirB $tmp/b
    mkdir -p $dirA $dirB

    echo "── Paste curl A, then an empty line to finish ──" >&2
    while read -l line
        test -z "$line"; and break
        echo $line
    end >$dirA/curl.txt
    echo "── Paste curl B, then an empty line to finish ──" >&2
    while read -l line
        test -z "$line"; and break
        echo $line
    end >$dirB/curl.txt

    for pair in "A:$dirA" "B:$dirB"
        set -l label (string split -f1 : $pair)
        set -l dir (string split -f2 : $pair)
        if not string match -qr 'curl' <$dir/curl.txt
            echo "loadtest-cmp: curl $label is empty or not a curl command" >&2
            rm -rf $tmp
            return 1
        end
    end

    # ---- run A, then B --------------------------------------------------------
    set -l reqinfo ""
    set -q _flag_requests; and set reqinfo " · $_flag_requests reqs"
    set_color --bold cyan
    echo "▶ loadtest-cmp — $concurrent VUs · $duration$reqinfo · fail over $maxtime"
    set_color normal

    echo "  ⏱  stressing A …" >&2
    __loadtest_cmp_run $dirA $options $dirA/summary.json
    set -l rcA $status
    echo "  ⏱  stressing B …" >&2
    __loadtest_cmp_run $dirB $options $dirB/summary.json
    set -l rcB $status

    for pair in "A:$dirA:$rcA" "B:$dirB:$rcB"
        set -l label (string split -f1 : $pair)
        set -l dir (string split -f2 : $pair)
        if not test -s $dir/summary.json
            echo "loadtest-cmp: run $label produced no results — k6 output:" >&2
            cat $dir/k6.log >&2
            rm -rf $tmp
            return 1
        end
    end

    # ---- compare --------------------------------------------------------------
    echo ""
    if command -v python3 >/dev/null 2>&1
        __loadtest_cmp_table $dirA/summary.json $dirB/summary.json $maxms $dirA/url $dirB/url
    else
        echo "(python3 not found — showing raw k6 summaries)"
        echo "── A ──"; cat $dirA/k6.log
        echo "── B ──"; cat $dirB/k6.log
    end

    rm -rf $tmp
    # non-zero if either side breached its threshold
    test $rcA -ne 0; and set rcB $rcA
    return $rcB
end

function __loadtest_cmp_run --description 'internal: parse a curl, generate a k6 script, run it with a summary export'
    set -l dir $argv[1]
    set -l options $argv[2]
    set -l summary $argv[3]

    if not __loadtest_parse_curl $dir/curl.txt $dir
        return 2
    end

    if not test -s $dir/url
        echo "loadtest-cmp: could not find a URL in the curl command" >&2
        return 2
    end

    echo "import http from 'k6/http';

const METHOD  = open('./method');
const URL     = open('./url');
const RAWBODY = open('./body');
const BODY    = RAWBODY.length > 0 ? RAWBODY : null;
const HEADERS = {};
open('./headers').split(String.fromCharCode(10)).forEach(function (line) {
  if (!line) return;
  const idx = line.indexOf(':');
  if (idx < 0) return;
  HEADERS[line.slice(0, idx).trim()] = line.slice(idx + 1).trim();
});

export const options = $options;

export default function () {
  http.request(METHOD, URL, BODY, { headers: HEADERS });
}" >$dir/script.js

    k6 run --summary-export=$summary $dir/script.js >$dir/k6.log 2>&1
    return $status
end

function __loadtest_cmp_seconds --description 'internal: parse a k6-style duration into whole seconds'
    set -l dur $argv[1]
    if string match -qr '^[0-9]+$' -- $dur
        echo $dur
        return 0
    end
    set -l total 0
    set -l h (string match -rg '([0-9]+)h' -- $dur)
    test -n "$h"; and set total (math "$total + $h x 3600")
    set -l m (string match -rg '([0-9]+)m' -- $dur)
    test -n "$m"; and set total (math "$total + $m x 60")
    set -l s (string match -rg '([0-9]+)s' -- $dur)
    test -n "$s"; and set total (math "$total + $s")
    echo $total
end

function __loadtest_cmp_table --description 'internal: render the A/B comparison table from two k6 summary exports'
    python3 -c '
import json, sys

fa, fb, maxms, ua, ub = sys.argv[1], sys.argv[2], float(sys.argv[3]), sys.argv[4], sys.argv[5]

def load(f):
    m = json.load(open(f))["metrics"]
    d = m["http_req_duration"]
    return {
        "reqs":  m["http_reqs"]["count"],
        "rps":   m["http_reqs"]["rate"],
        "err":   m["http_req_failed"]["value"] * 100,
        "avg":   d["avg"],
        "p95":   d["p(95)"],
        "max":   d["max"],
    }

def url(f):
    try:
        return open(f).read().strip()
    except Exception:
        return "?"

a, b = load(fa), load(fb)
ua, ub = url(ua), url(ub)

def win(key, lower_better):
    va, vb = a[key], b[key]
    if abs(va - vb) < 1e-9:
        return "  ", "  "
    a_better = (va < vb) if lower_better else (va > vb)
    return ("◀ ", "  ") if a_better else ("  ", " ▶")

def pct(va, vb):
    if vb == 0:
        return ""
    return "%+.0f%%" % ((va - vb) / vb * 100)

def fmt(v, unit=""):
    return ("%.2f%s" % (v, unit)) if unit else ("%.0f" % v)

rows = [
    ("requests",   "reqs", False, ""),
    ("req/s",      "rps",  False, ""),
    ("error %",    "err",  True,  "%"),
    ("latency avg","avg",  True,  "ms"),
    ("latency p95","p95",  True,  "ms"),
    ("latency max","max",  True,  "ms"),
]

print("  \033[1m%-14s %14s   %-14s\033[0m" % ("metric", "A", "B"))
print("  " + "-" * 46)
for name, key, lower, unit in rows:
    wa, wb = win(key, lower)
    va = ("%.2f" % a[key]) if unit else ("%.1f" % a[key] if key=="rps" else "%.0f" % a[key])
    vb = ("%.2f" % b[key]) if unit else ("%.1f" % b[key] if key=="rps" else "%.0f" % b[key])
    print("  %-14s %s%12s   %s%-12s  %s" % (name, wa, va+unit, wb, vb+unit, pct(a[key], b[key])))

print()
ta = "PASS" if a["max"] < maxms else "FAIL"
tb = "PASS" if b["max"] < maxms else "FAIL"
def col(t): return ("\033[32m"+t+"\033[0m") if t=="PASS" else ("\033[31m"+t+"\033[0m")
print("  threshold (max < %dms): A %s   B %s" % (int(maxms), col(ta), col(tb)))

# verdict by p95 (primary), then rps
if abs(a["p95"] - b["p95"]) < 1e-9:
    verdict = "A and B are effectively tied on p95 latency"
elif a["p95"] < b["p95"]:
    verdict = "\033[1mA wins\033[0m — %.0f%% lower p95 latency" % ((b["p95"]-a["p95"])/b["p95"]*100)
else:
    verdict = "\033[1mB wins\033[0m — %.0f%% lower p95 latency" % ((a["p95"]-b["p95"])/a["p95"]*100)
print()
print("  A: " + ua)
print("  B: " + ub)
print("  → " + verdict)
' $argv
end
