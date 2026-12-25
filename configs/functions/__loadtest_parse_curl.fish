# ------------------------------------------------------------------------------
# ina-cli managed file. Under ~/.config this is a deployed copy that
# `ina-cli update` overwrites: put your own changes in local.fish / local.conf
# (see ~/.config/INA.CLI.md). In the ina-cli repo, edit it and redeploy.
# ------------------------------------------------------------------------------

# Parse a pasted curl command WITHOUT running it. The text is tokenised like a
# POSIX shell would ('…', "…", $'…', backslash escapes and line continuations),
# but anything that would make a shell execute something (; | & ` $( < >) is
# rejected. Writes method, url, body and headers files into the output dir.
function __loadtest_parse_curl --description 'internal: tokenise a curl command (never executes it) into method/url/body/headers files'
    set -l curl_file $argv[1]
    set -l out $argv[2]
    if not command -v python3 >/dev/null 2>&1
        echo "loadtest: python3 is needed to read the curl command" >&2
        return 1
    end
    python3 -I -c '
import base64, sys, os

src, out = sys.argv[1], sys.argv[2]
text = open(src, encoding="utf-8", errors="replace").read()

def fail(msg):
    sys.stderr.write("loadtest: " + msg + "\n")
    sys.exit(3)

ESC = {"n": "\n", "t": "\t", "r": "\r", "\x5c": "\x5c", "\x27": "\x27", "\"": "\"",
       "a": "\a", "b": "\b", "e": "\x1b", "E": "\x1b", "f": "\f", "v": "\v", "?": "?"}

def tokens(s):
    i, n, cur, have, out = 0, len(s), [], False, []
    def flush():
        nonlocal cur, have
        if have:
            out.append("".join(cur))
        cur, have = [], False
    while i < n:
        c = s[i]
        if c == "\x5c":
            if i + 1 < n and s[i + 1] == "\n":
                i += 2; continue
            if i + 1 < n:
                cur.append(s[i + 1]); have = True; i += 2; continue
            i += 1; continue
        if c in " \t":
            flush(); i += 1; continue
        if c == "\n":
            flush(); i += 1; continue
        if c == "\x27":
            j = s.find("\x27", i + 1)
            if j < 0: fail("unterminated single quote in the curl command")
            cur.append(s[i + 1:j]); have = True; i = j + 1; continue
        if c == "$" and i + 1 < n and s[i + 1] == "\x27":
            i += 2; have = True
            while True:
                if i >= n: fail("unterminated $\x27…\x27 string in the curl command")
                c = s[i]
                if c == "\x27": i += 1; break
                if c == "\x5c" and i + 1 < n:
                    d = s[i + 1]
                    if d in ESC: cur.append(ESC[d]); i += 2; continue
                    if d == "x":
                        h = ""; i += 2
                        while i < n and len(h) < 2 and s[i] in "0123456789abcdefABCDEF": h += s[i]; i += 1
                        cur.append(chr(int(h, 16)) if h else "\x5cx"); continue
                    if d in "uU":
                        h = ""; i += 2; m = 4 if d == "u" else 8
                        while i < n and len(h) < m and s[i] in "0123456789abcdefABCDEF": h += s[i]; i += 1
                        cur.append(chr(int(h, 16)) if h else "\x5c" + d); continue
                    if d in "01234567":
                        h = ""; i += 1
                        while i < n and len(h) < 3 and s[i] in "01234567": h += s[i]; i += 1
                        cur.append(chr(int(h, 8))); continue
                    cur.append("\x5c" + d); i += 2; continue
                cur.append(c); i += 1
            continue
        if c == "\"":
            i += 1; have = True
            while True:
                if i >= n: fail("unterminated double quote in the curl command")
                c = s[i]
                if c == "\"": i += 1; break
                if c == "\x5c" and i + 1 < n:
                    d = s[i + 1]
                    if d == "\n": i += 2; continue
                    if d in "\"\x5c$`": cur.append(d); i += 2; continue
                    cur.append("\x5c"); i += 1; continue
                if c == "`" or (c == "$" and i + 1 < n and s[i + 1] in "({"):
                    fail("the curl command contains a shell substitution; refusing to read it")
                cur.append(c); i += 1
            continue
        if c in ";|&<>`" or (c == "$" and i + 1 < n and s[i + 1] in "({"):
            fail("the curl command contains shell syntax (" + c + "); paste a single curl command")
        cur.append(c); have = True; i += 1
    flush()
    return out

argv = tokens(text)
if not argv or os.path.basename(argv[0]) != "curl":
    fail("the text does not start with a curl command")

method = url = body = ""
headers = []
TWO = {"-o", "--output", "-m", "--max-time", "--connect-timeout", "-w", "--write-out",
       "-x", "--proxy", "-c", "--cookie-jar", "-T", "--upload-file", "--retry"}
DATA = {"-d", "--data", "--data-raw", "--data-binary", "--data-ascii", "--data-urlencode"}
a = argv[1:]
k = 0
def nxt():
    global k
    v = a[k + 1] if k + 1 < len(a) else ""
    k += 2
    return v
while k < len(a):
    t = a[k]
    if t in ("-X", "--request"): method = nxt()
    elif t in ("-H", "--header"): headers.append(nxt())
    elif t in ("-A", "--user-agent"): headers.append("User-Agent: " + nxt())
    elif t in ("-e", "--referer"): headers.append("Referer: " + nxt())
    elif t in ("-b", "--cookie"): headers.append("Cookie: " + nxt())
    elif t in ("-u", "--user"):
        headers.append("Authorization: Basic " + base64.b64encode(nxt().encode()).decode())
    elif t in DATA: body = nxt()
    elif t == "--url": url = nxt()
    elif t in TWO: nxt()
    elif t.startswith("-"): k += 1
    else: url = t; k += 1
import re
if re.search("[\x00-\x1f\x7f-\x9f]", method + url):
    fail("the URL or method contains control characters; refusing to use it")
if not method:
    method = "POST" if body else "GET"
for name, val in (("method", method), ("url", url), ("body", body)):
    with open(os.path.join(out, name), "w") as f: f.write(val)
with open(os.path.join(out, "headers"), "w") as f:
    for h in headers: f.write(h + "\n")
' $curl_file $out
end
