#!/usr/bin/env bash
# ZeroDay diagnostics. Read-only: it changes nothing, needs no password and does
# not close Steam. It collects what is needed to see why ZeroDay or GET GAME is
# not working, encrypts the report so only the ZeroDay developer can read it,
# and sends it. Steam IDs, the user name and the host name are removed first.
#
#   curl -fsSL https://raw.githubusercontent.com/YAHUkhannan/zeroday/main/tools/diagnose.sh | bash

ZD_TOPIC="zd-diag-96f13d2183e045d72cc3f87b"
ZD_PUBKEY='-----BEGIN PUBLIC KEY-----
MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEAwBzmHTnnD1FBdf0tQSyE
npyMvVmCNPPFQyalhuROtS7TO1UFSWkpgJ9nq3ZxWhb0qSSJR7lk9gOrj12CyIGY
xvsX+XvAgyqNWbBP8u5vudaizUqHicXh1WNPBbJ+oPHWXU/dTQAZmzLJj8spc0Dr
D9Z8xlB07QYc5YlrUiDERyzRznjsVaX0fPuKV2gY7HogA8rqKklkc1sfASw3wgVh
fHXrEzkZTPiINLprIAIqJduhguLU7X/SMGOT1OhNU1gp1UDpvKbZtjnE7R9SzSx4
sRxWBO3Z0ND4sqN3C8AzAbDHLZkR/NGyLegG4VIckDkgQO1nw3yHkV+38+ZPj0O5
XgWpyvjRUxY5vbTRJ5/8Yymu7RPupijy4Dq4npHWCn7w8TVQ3lBvUqZt3GfRMtMo
i1NylrdDHuo4gHtn4RsvAbX1uDRNorq9+y9zIgLCsWmkjg3fKJmNDI+pj6JSbEdR
6jaFCJyRggXL9sXMC7UYTQEznb8r8D3WCR5h6SjOVGBlAgMBAAE=
-----END PUBLIC KEY-----'
ZD_REPO_RAW="https://raw.githubusercontent.com/YAHUkhannan/zeroday/main"

zd_main() {
set -u
umask 077
local work report id code
work=$(mktemp -d) || { echo "Could not create a temporary folder."; return 1; }
trap 'rm -rf "$work"' EXIT
report="$work/report.txt"
id="$(date +%Y%m%d-%H%M%S)-$(head -c 4 /dev/urandom | od -An -tx1 | tr -d ' \n')"
code=$(printf '%s' "${id##*-}" | tr 'a-f' 'A-F')

say() { printf '%s\n' "$*"; }
sec() { printf '\n==================== %s ====================\n' "$*" >> "$report"; }
put() { printf '%s\n' "$*" >> "$report"; }
run() { printf '$ %s\n' "$*" >> "$report"; timeout 20 bash -c "$*" >> "$report" 2>&1 < /dev/null; printf '[exit %s]\n' "$?" >> "$report"; }
verdict=()
flag() { verdict+=("$*"); }

clear 2>/dev/null
say ""
say "  ZeroDay check"
say "  -------------"
say "  This takes about a minute. You don't need to do anything."
say "  Nothing on your Steam Deck is changed."
say ""

put "ZeroDay diagnostic report $id"
put "Generated: $(date -Is)"

# ------------------------------------------------------------------ system
say "  [1/7] Looking at the system..."
sec "SYSTEM"
run 'grep -E "^(PRETTY_NAME|NAME|VERSION_ID|BUILD_ID|VARIANT_ID)=" /etc/os-release'
run 'uname -r'
run 'cat /sys/devices/virtual/dmi/id/board_name /sys/devices/virtual/dmi/id/product_name 2>/dev/null'
run 'uptime'
run 'df -h / "$HOME" /run/media/* 2>/dev/null'
run 'free -h'
put "Session: XDG_CURRENT_DESKTOP=${XDG_CURRENT_DESKTOP:-} XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-} gamescope=$(pgrep -x gamescope >/dev/null && echo running || echo no)"
run 'findmnt -no OPTIONS /usr'
run 'command -v steamos-readonly steam steam-jupiter python3 openssl curl'

# ------------------------------------------------------------------ steam
say "  [2/7] Looking at Steam..."
sec "STEAM INSTALL"
local root=""
for r in "$HOME/.local/share/Steam" "$HOME/.steam/steam" "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
	if [ -d "$r/steamrt64" ] || [ -f "$r/steam.sh" ]; then root=$(readlink -f "$r"); break; fi
done
put "Steam root: ${root:-NOT FOUND}"
[ -z "$root" ] && flag "Steam folder not found"
local build="unknown" chash="missing" uhash="missing" channel=""
if [ -n "$root" ]; then
	run "ls -la '$root' | head -60"
	channel=$(cat "$root/package/beta" 2>/dev/null)
	put "Update channel (package/beta): ${channel:-stable}"
	for m in "$root"/package/steam_client_*steamrt64.manifest; do
		[ -f "$m" ] || continue
		put "$(basename "$m"): $(grep -m1 '"version"' "$m" | tr -s ' \t' ' ')"
	done
	local mf="$root/package/steam_client_${channel:+${channel}_}steamrt64.manifest"
	[ -f "$mf" ] || mf="$root/package/steam_client_steamrt64.manifest"
	build=$(grep -m1 '"version"' "$mf" 2>/dev/null | grep -o '[0-9]\+' | head -1)
	build=${build:-unknown}
	chash=$(sha256sum "$root/steamrt64/steamclient.so" 2>/dev/null | cut -d' ' -f1); chash=${chash:-missing}
	uhash=$(sha256sum "$root/steamrt64/steamui.so" 2>/dev/null | cut -d' ' -f1); uhash=${uhash:-missing}
	put "Installed build: $build"
	put "steamclient.so sha256: $chash"
	put "steamui.so sha256: $uhash"
	run "cat '$root/steam.cfg' 2>/dev/null"
	run "ls -la '$root/steamrt64/steamclient.so' '$root/steamrt64/steamui.so' '$root/steamrt64/steam' '$root/steamrt64/steamwebhelper'"
fi

local policy="$work/policy.json" latest_payload="" supported="unknown"
if curl -fsSL -m 15 "$ZD_REPO_RAW/installer/steam-compatibility.json" -o "$policy" 2>/dev/null && command -v python3 >/dev/null; then
	read -r supported latest_payload < <(python3 -I - "$policy" "$chash" "$uhash" <<'PY'
import json,sys
p=json.load(open(sys.argv[1]))
ok=any(c["steamclient_sha256"]==sys.argv[2] and c["steamui_sha256"]==sys.argv[3] for c in p["clients"])
print("yes" if ok else "no", p["payload"]["ZeroDay.so"])
PY
)
	put "Supported builds: $(python3 -I -c 'import json,sys;print(", ".join(c["build"] for c in json.load(open(sys.argv[1]))["clients"]))' "$policy")"
fi
put "This Steam is supported by the latest ZeroDay: $supported"
[ "$supported" = no ] && flag "Steam build $build is not one ZeroDay supports"

# ------------------------------------------------------------------ zeroday
say "  [3/7] Looking at ZeroDay..."
sec "ZERODAY INSTALL"
local zd="$HOME/.local/share/ZeroDay"
run "ls -la '$zd' 2>/dev/null | grep -v '\.bak\|before-'"
local zhash; zhash=$(sha256sum "$zd/ZeroDay.so" 2>/dev/null | cut -d' ' -f1)
put "ZeroDay.so sha256: ${zhash:-missing}"
put "Latest release ZeroDay.so: ${latest_payload:-unknown}"
if [ -z "$zhash" ]; then flag "ZeroDay is not installed (no ZeroDay.so)"
elif [ -n "$latest_payload" ] && [ "$zhash" != "$latest_payload" ]; then flag "ZeroDay is not the latest version"
fi
run "ldd --version | head -n 1"
if [ -n "$zhash" ]; then
	local ldso=/lib64/ld-linux-x86-64.so.2
	[ -x "$ldso" ] || ldso=/usr/lib/ld-linux-x86-64.so.2
	put "\$ $ldso --list ZeroDay.so"
	"$ldso" --list "$zd/ZeroDay.so" > "$work/ldlist.txt" 2>&1
	cat "$work/ldlist.txt" >> "$report"
	if grep -q -E "not found|cannot open|error" "$work/ldlist.txt"; then
		flag "This system cannot load ZeroDay.so: $(grep -m1 -E 'not found|cannot open|error' "$work/ldlist.txt" | sed 's/^[[:space:]]*//')"
	fi
fi
if [ -f "$zd/client-update-pending" ]; then flag "ZeroDay is switched off: a Steam update is pending (client-update-pending)"; fi
run "ls -la '$zd/client-update-pending' 2>/dev/null"
run "ls -la '$HOME/.config/ZeroDay' 2>/dev/null"
run "grep -n -E '^(SafeMode|WarnHashMissmatch|MrcServer|KeyVault|TicketHarvest|LogLevels|API):' '$HOME/.config/ZeroDay/config.yaml'"
run "tail -n 80 '$zd/install.log' 2>/dev/null"

sec "LAUNCHER"
local jup=/usr/bin/steam-jupiter
run "ls -la /usr/bin/steam /usr/bin/steam-jupiter /usr/lib/steam/bin_steam.sh /usr/local/share/zeroday/steam-jupiter.patched /usr/local/bin/zeroday-repatch.sh /etc/pacman.d/hooks/zeroday-steam.hook 2>&1"
run "grep -n -E 'LD_AUDIT|ZeroDay|STEAM_FORCE_CLIENT' $jup /usr/lib/steam/bin_steam.sh 2>/dev/null"
run "pacman -Qo $jup 2>/dev/null; pacman -Q steam steam-jupiter-stable steam-jupiter-main 2>/dev/null"
if ! grep -q 'ZeroDay' "$jup" 2>/dev/null; then flag "Steam's launcher has no ZeroDay line, so Steam starts without ZeroDay"; fi
run "systemctl --user --no-pager is-enabled zeroday-repatch.service zeroday-mrc-proxy.service 2>&1"
run "systemctl --user --no-pager status zeroday-repatch.service 2>&1 | tail -n 15"

# ------------------------------------------------------------------ running
say "  [4/7] Checking whether ZeroDay is running inside Steam..."
sec "RUNNING STEAM"
local loaded=no anysteam=no
for p in $(pgrep -x steam 2>/dev/null); do
	anysteam=yes
	put "--- steam pid $p"
	put "exe: $(readlink /proc/$p/exe 2>/dev/null)"
	put "cmd: $(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null | cut -c1-300)"
	put "LD_AUDIT: $(tr '\0' '\n' < /proc/$p/environ 2>/dev/null | grep '^LD_AUDIT=' | cut -c10-)"
	if grep -q 'ZeroDay.so' /proc/$p/maps 2>/dev/null; then put "ZeroDay loaded: yes"; loaded=yes; else put "ZeroDay loaded: no"; fi
done
[ "$anysteam" = no ] && { put "Steam is not running"; flag "Steam was not running during the check"; }
[ "$anysteam" = yes ] && [ "$loaded" = no ] && flag "Steam is running but ZeroDay is not loaded in it"
run "ps -eo pid,ppid,etime,args | grep -E 'steam|gamescope' | grep -v grep | cut -c1-220 | head -40"

# ------------------------------------------------------------------ get game
say "  [5/7] Checking the GET GAME button..."
sec "GET GAME"
local cef=""
[ -n "$root" ] && cef="$root/.cef-enable-remote-debugging"
if [ -n "$cef" ] && [ -e "$cef" ]; then put "Store debugger switch file: present"; else put "Store debugger switch file: MISSING"; flag "Steam's store debugger switch file is missing, so GET GAME cannot appear"; fi
run "ss -ltnp 2>/dev/null | grep -E ':(8080|8081|8082|9222|9080) '"
run "cat '$root/config/htmlcache/DevToolsActivePort' 2>/dev/null"
if curl -s -m 5 http://127.0.0.1:8080/json > "$work/targets.json" 2>/dev/null && [ -s "$work/targets.json" ]; then
	put "Debugger port 8080: open"
	command -v python3 >/dev/null && python3 -I - "$work/targets.json" >> "$report" 2>&1 <<'PY'
import json,sys
for t in json.load(open(sys.argv[1])):
    print("  target:", t.get("type"), "|", t.get("title","")[:60], "|", t.get("url","")[:120])
PY
else
	put "Debugger port 8080: closed"
	[ "$anysteam" = yes ] && flag "Steam's store debugger port is closed, so GET GAME cannot attach"
fi
run "ls -la '$HOME/homebrew/plugins' 2>/dev/null"

# ------------------------------------------------------------------ logs
say "  [6/7] Reading the logs..."
sec "ZERODAY LOG"
local log="$HOME/.ZeroDay.log"
if [ -f "$log" ]; then
	run "ls -la '$log'"
	run "grep -a 'Hooks:' '$log' | tail -n 3"
	run "grep -a -E 'Grab' '$log' | tail -n 30"
	run "grep -a -E '\[(Error|Warn|Notify[^]]*Error)' '$log' | cut -c15- | sort | uniq -c | sort -rn | head -n 60"
	run "grep -a -E 'manifest lookup|Failed to|Aborting|hash' '$log' | tail -n 40"
	run "head -n 40 '$log'"
	run "tail -n 150 '$log'"
	local hooks; hooks=$(grep -a -o 'Hooks: [0-9]* of [0-9]*' "$log" | tail -1)
	if [ -z "$hooks" ]; then
		[ "$loaded" = yes ] && flag "ZeroDay is loaded but never finished placing its hooks"
	else
		set -- ${hooks#Hooks: }
		[ "$1" != "$3" ] && flag "Only $hooks placed"
	fi
	grep -a -q 'Aborting' "$log" && flag "ZeroDay aborted at startup (see log)"
else
	put "No ZeroDay log at $log"
	flag "ZeroDay has never run (no log file)"
fi
sec "STEAM LOGS"
if [ -n "$root" ]; then
	run "tail -n 40 '$root/logs/bootstrap_log.txt'"
	run "grep -a -E 'webhelper|Startup|error|Error|fail|Fail|assert' '$root/logs/console_log.txt' | tail -n 80"
	run "tail -n 40 '$root/logs/webhelper.txt'"
	run "tail -n 30 '$root/logs/content_log.txt'"
	run "ls -la /tmp/dumps 2>/dev/null | tail -n 10"
fi

# ------------------------------------------------------------------ network
say "  [7/7] Testing the download servers..."
sec "MANIFEST PROXY"
run "systemctl --user --no-pager is-active zeroday-mrc-proxy.service"
run "journalctl --user -u zeroday-mrc-proxy.service --no-pager -n 30 -o short-iso 2>/dev/null"
run "curl -sS -m 20 -w ' [http %{http_code}, %{time_total}s]' http://127.0.0.1:9080/manifest/2383201/6990912997922452095"
sec "SERVERS"
probe() {
	local name=$1 url=$2; shift 2
	local host; host=$(printf '%s' "$url" | sed -E 's#^[a-z]+://([^/:]+).*#\1#')
	local ip; ip=$(getent ahostsv4 "$host" 2>/dev/null | awk 'NR==1{print $1}')
	local r; r=$(curl -sS -o /dev/null -m 12 -w '%{http_code} %{time_total}s' "$@" "$url" 2>&1 | tail -n 1)
	printf '%-14s dns=%-16s %s\n' "$name" "${ip:-FAILED}" "$r"
}
{
	probe github        https://github.com &
	probe valve-cdn     https://client-update.steamstatic.com/steam_client_steamdeck_stable_steamrt64 &
	probe steam-store   "https://store.steampowered.com/api/appdetails?appids=1086940&filters=basic" &
	probe steamrun      https://manifest.steam.run/api/manifest/6990912997922452095 &
	probe 20770407      https://20770407.xyz/manifest/2383201/6990912997922452095 &
	probe manifestdex   https://manifest.manifestdex.com/6990912997922452095 -A ManifestDeX/1.0 &
	probe wudrm         http://gmrc.wudrm.com/manifest/6990912997922452095 &
	probe depotkeys     https://api.993499094.xyz/depotkeys.json -r 0-100 &
	probe servergamer   https://tickets.servergamer.win/ &
	probe bifrost       https://ticket.bifrosthub.ru/ &
	probe luastools     https://manifest.luastools.xyz/m/2383201/6990912997922452095 -r 0-3 &
	wait
} >> "$report" 2>&1
run "resolvectl status 2>/dev/null | grep -E 'Current DNS|DNS Servers' | head -n 4"

# ------------------------------------------------------------------ summary
{
	printf '\n==================== VERDICT ====================\n'
	if [ ${#verdict[@]} -eq 0 ]; then echo "No obvious problem found."; else printf -- '- %s\n' "${verdict[@]}"; fi
} > "$work/verdict.txt"
cat "$work/verdict.txt" "$report" > "$work/full.txt"

# Remove personal identifiers before anything leaves the machine.
local me host; me=$(id -un); host=$(uname -n)
sed -E -e "s/7656119[0-9]{10}/[steamid]/g" \
	-e "s#/home/$me#~#g" -e "s/\\b$me\\b/[user]/g" -e "s/\\b$host\\b/[host]/g" \
	"$work/full.txt" > "$work/clean.txt"

# Encrypt: a fresh AES key for this report, wrapped with the developer's public key.
local sent=no
if command -v openssl >/dev/null; then
	printf '%s\n' "$ZD_PUBKEY" > "$work/pub.pem"
	openssl rand -hex 32 > "$work/key"
	gzip -9c "$work/clean.txt" | openssl enc -aes-256-cbc -pbkdf2 -salt -pass file:"$work/key" -out "$work/body.bin" 2>/dev/null &&
	openssl pkeyutl -encrypt -pubin -inkey "$work/pub.pem" -pkeyopt rsa_padding_mode:oaep -in "$work/key" -out "$work/key.bin" 2>/dev/null &&
	{ echo "ZDREPORT1 $id"; base64 -w0 "$work/key.bin"; echo; base64 -w0 "$work/body.bin"; echo; } > "$work/zd-$id.txt" &&
	curl -fsS -m 60 -T "$work/zd-$id.txt" -H "Filename: zd-$id.txt" -H "Title: ZeroDay report $code" \
		"https://ntfy.sh/$ZD_TOPIC" > /dev/null 2>&1 && sent=yes
fi

say ""
if [ "$sent" = yes ]; then
	say "  Done! The report was sent."
	say ""
	say "  Your code is:  $code"
	say ""
	say "  You can close this window now."
else
	say "  The report could not be sent."
	say "  Please take a photo of this screen and send it."
	say ""
	cat "$work/verdict.txt"
	cp "$work/clean.txt" "$HOME/zeroday-report-$code.txt" 2>/dev/null && say "  (Saved as zeroday-report-$code.txt in your home folder.)"
fi
say ""
}

zd_main "$@"
