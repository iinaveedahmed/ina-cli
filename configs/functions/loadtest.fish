# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

function loadtest --description 'Load-test any curl command with k6 (reads curl from clipboard or stdin)'
    argparse h/help c/concurrent= t/time= n/requests= m/max-time= ramp no-ramp -- $argv
    or return 2

    if set -q _flag_help
        echo "loadtest — load-test any curl command with k6"
        echo ""
        echo "Usage: loadtest [options]        # reads a curl from the clipboard"
        echo "       <cmd> | loadtest [options] # or from stdin when piped"
        echo ""
        echo "Copy a request as cURL (browser DevTools → Copy → Copy as cURL,"
        echo "or Postman/Insomnia), then run loadtest."
        echo ""
        echo "Options:"
        echo "  -c, --concurrent N   concurrent virtual users        (default 10)"
        echo "  -t, --time DUR       test duration, e.g. 30s 2m 1h   (default 10s)"
        echo "  -n, --requests N     total request count; switches to a fixed-count"
        echo "                       run and uses --time as a safety cap (default: off)"
        echo "      --ramp           ramp VUs up→hold→down (default, time mode only)"
        echo "      --no-ramp        hold a constant VU count instead of ramping"
        echo "  -m, --max-time DUR   any response slower than this fails the run,"
        echo "                       e.g. 500ms 1s 2s                 (default 1s)"
        echo "  -h, --help           show this help"
        echo ""
        echo "Examples:"
        echo "  loadtest                       # 10 VUs, 10s, ramped, fail over 1s"
        echo "  loadtest -c 50 -t 30s          # 50 VUs for 30s"
        echo "  loadtest -n 1000 -c 20         # 1000 requests across 20 VUs"
        echo "  loadtest -c 100 -t 1m -m 800ms # 100 VUs, 1m, fail over 800ms"
        return 0
    end

    if not command -v k6 >/dev/null 2>&1
        echo "loadtest: k6 is not installed (try: paru -S k6-bin)" >&2
        return 127
    end

    # ---- resolve options ------------------------------------------------------
    set -l concurrent 10
    set -q _flag_concurrent; and set concurrent $_flag_concurrent
    set -l duration 10s
    set -q _flag_time; and set duration $_flag_time
    set -l maxtime 1s
    set -q _flag_max_time; and set maxtime $_flag_max_time
    set -l ramp 1
    set -q _flag_no_ramp; and set ramp 0

    if not string match -qr '^[0-9]+$' -- $concurrent; or test $concurrent -lt 1
        echo "loadtest: --concurrent must be a positive integer (got '$concurrent')" >&2
        return 2
    end

    # --max-time → milliseconds
    set -l maxms
    if string match -qr '^[0-9]+ms$' -- $maxtime
        set maxms (string replace ms '' $maxtime)
    else if string match -qr '^[0-9]+s$' -- $maxtime
        set maxms (math (string replace s '' $maxtime) x 1000)
    else if string match -qr '^[0-9]+$' -- $maxtime
        set maxms $maxtime
    else
        echo "loadtest: --max-time must look like 500ms, 1s or 2s (got '$maxtime')" >&2
        return 2
    end

    # ---- capture the curl input ----------------------------------------------
    set -l tmp (mktemp -d)
    if not isatty stdin
        cat >$tmp/curl.txt
    else if command -v wl-paste >/dev/null 2>&1
        wl-paste >$tmp/curl.txt 2>/dev/null
    else if command -v xclip >/dev/null 2>&1
        xclip -selection clipboard -o >$tmp/curl.txt 2>/dev/null
    else if command -v xsel >/dev/null 2>&1
        xsel -b >$tmp/curl.txt 2>/dev/null
    else if command -v pbpaste >/dev/null 2>&1
        pbpaste >$tmp/curl.txt 2>/dev/null
    else
        echo "loadtest: no clipboard tool found (wl-paste/xclip/xsel/pbpaste) — pipe the curl on stdin instead" >&2
        rm -rf $tmp
        return 1
    end

    if not string match -qr 'curl' <$tmp/curl.txt
        echo "loadtest: clipboard/stdin does not contain a curl command" >&2
        echo "          copy a request as cURL first, or pipe one in." >&2
        rm -rf $tmp
        return 1
    end

    # ---- parse the curl (tokenised, never executed) ----------------------------
    if not __loadtest_parse_curl $tmp/curl.txt $tmp
        rm -rf $tmp 2>/dev/null
        return 2
    end

    if not test -s $tmp/url
        echo "loadtest: could not find a URL in the curl command" >&2
        rm -rf $tmp
        return 1
    end

    # ---- build the k6 options -------------------------------------------------
    set -l thresholds "\"http_req_duration\":[{\"threshold\":\"max<$maxms\",\"abortOnFail\":true}]"
    set -l scenario
    if set -q _flag_requests
        if not string match -qr '^[0-9]+$' -- $_flag_requests; or test $_flag_requests -lt 1
            echo "loadtest: --requests must be a positive integer (got '$_flag_requests')" >&2
            rm -rf $tmp
            return 2
        end
        set scenario "\"executor\":\"shared-iterations\",\"vus\":$concurrent,\"iterations\":$_flag_requests,\"maxDuration\":\"$duration\""
    else if test $ramp -eq 1
        set -l secs (__loadtest_seconds $duration)
        if test -z "$secs"; or test $secs -lt 1
            echo "loadtest: --time must look like 30s, 2m or 1h (got '$duration')" >&2
            rm -rf $tmp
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

    # ---- generate the k6 script ----------------------------------------------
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
}" >$tmp/script.js

    # ---- summarise + run ------------------------------------------------------
    set -l p_method (cat $tmp/method)
    set -l p_url (cat $tmp/url)
    set -l p_headers (count < $tmp/headers)
    set -l p_body ""
    test -s $tmp/body; and set p_body " · body "(wc -c <$tmp/body | string trim)"B"

    set_color --bold cyan
    echo "▶ loadtest"
    set_color normal
    echo "  request  $p_method $p_url"
    echo "  headers  $p_headers$p_body"
    if set -q _flag_requests
        echo "  load     $_flag_requests requests · $concurrent VUs · cap $duration"
    else if test $ramp -eq 1
        echo "  load     $concurrent VUs · $duration · ramped"
    else
        echo "  load     $concurrent VUs · $duration · constant"
    end
    echo "  fail if  any response > $maxtime"
    echo ""

    k6 run $tmp/script.js
    set -l rc $status

    rm -rf $tmp
    return $rc
end

function __loadtest_seconds --description 'internal: parse a k6-style duration into whole seconds'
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
