#!/bin/bash
# Sends an ntfy message for every successful SSH login, OpenSSH and Tailscale SSH.
# Run it on your own machine; it installs on each server over ssh, using sudo by key:
#
#   setup/ssh-login-alerts.sh                 every host in ~/.config/dotfiles-hosts
#   setup/ssh-login-alerts.sh server1         only the named hosts
#   QUIET="backup deploy" setup/ssh-login-alerts.sh
#
# After a login, more from the same account, address and key stay silent for 15
# minutes. The next message then says how many there were. Accounts in QUIET belong
# to machines that log in often: they get one silent message a day instead.
#
# It reads the system log rather than taking part in the login, so it cannot lock
# you out. If ntfy is down, messages wait and are sent later.
set -euo pipefail

self="${BASH_SOURCE[0]}"
hosts_file="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles-hosts"

if [ $# -eq 0 ] && [ -f "$hosts_file" ]; then
  while read -r h _; do case "$h" in ''|\#*) ;; *) set -- "$@" "$h";; esac; done < "$hosts_file"
fi
[ $# -gt 0 ] || { echo "Name the servers, or list them in $hosts_file" >&2; exit 1; }

if [ -z "${NTFY_URL:-}" ]; then
  read -rp "ntfy server, such as http://ntfy.example: " server
  read -rp "Topic [ssh-logins]: " topic
  read -rsp "Token (hidden as you paste): " token; echo
  [[ "$token" =~ ^tk_[A-Za-z0-9]+$ ]] || { echo "A token starts with tk_" >&2; exit 1; }
  # ntfy takes the whole Authorization header, base64url without padding
  auth=$(printf 'Bearer %s' "$token" | base64 | tr '+/' '-_' | tr -d '\n=')
  NTFY_URL="${server%/}/${topic:-ssh-logins}?auth=$auth"
fi
# Restricting the characters also makes it safe to place in the script below
[[ "$NTFY_URL" =~ ^https?://[A-Za-z0-9._:/-]+\?auth=[A-Za-z0-9_=%-]+$ ]] || { echo "The server should look like http://host, and the topic like ssh-logins" >&2; exit 1; }
[[ "${QUIET:-}" =~ ^[A-Za-z0-9._\ -]*$ ]] || { echo "QUIET should be account names separated by spaces." >&2; exit 1; }

failed=()
for h in "$@"; do
  echo "== $h"
  { printf "NTFY_URL='%s'\nQUIET='%s'\n" "$NTFY_URL" "${QUIET:-}"; sed '1,/^# --- on the server ---$/d' "$self"; } |
    ssh -A -o ConnectTimeout=10 "$h" sudo bash -s || failed+=("$h")
done
[ ${#failed[@]} -eq 0 ] || { echo; echo "Not installed on: ${failed[*]}"; exit 1; }
exit 0

# --- on the server ---
set -euo pipefail
command -v python3 > /dev/null || { echo "python3 is missing" >&2; exit 1; }

umask 077
printf '{"url": "%s", "quiet": "%s"}\n' "$NTFY_URL" "$QUIET" > /etc/ssh-login-alerts.json
umask 022

cat > /usr/local/sbin/ssh-login-alerts <<'PY'
#!/usr/bin/python3
"""Follow the system log and send an ntfy message for each successful SSH login."""
import json, os, re, socket, subprocess, sys, time, urllib.request

STATE = os.environ.get("STATE_DIRECTORY", "/var/lib/ssh-login-alerts")
CONF = json.load(open(os.environ.get("ALERTS_CONF", "/etc/ssh-login-alerts.json")))
QUIET = set(CONF["quiet"].split())
HOST = socket.gethostname().split(".")[0]
COOL_OFF, DAY = 15 * 60, 24 * 60 * 60

OPENSSH = re.compile(r"Accepted (\S+) for (\S+) from (\S+) port \d+ ssh2(?:: \S+ (SHA256:\S+))?")
TAILSCALE = re.compile(r'handling new SSH connection from (.+) \((\S+)\) to ssh-user "([^"]+)"')


def key_name(user, fingerprint):
    """The comment next to this key in the account's authorized_keys, if it has one."""
    try:
        path = os.path.expanduser(f"~{user}/.ssh/authorized_keys")
        out = subprocess.run(["ssh-keygen", "-lf", path], capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.SubprocessError):
        return ""
    for line in out.splitlines():
        parts = line.split()
        if len(parts) > 3 and parts[1] == fingerprint:
            name = " ".join(parts[2:-1])
            return "" if name == "no comment" else name
    return ""


def parse(entry):
    message = entry.get("MESSAGE")
    if isinstance(message, list):  # the journal's form for unusual bytes
        message = bytes(message).decode("utf-8", "replace")
    if not isinstance(message, str):
        return None
    if entry.get("_SYSTEMD_UNIT") == "tailscaled.service":
        m = TAILSCALE.search(message)
        return m and {"user": m[3], "addr": m[2], "how": f"Tailscale SSH as {m[1]}", "id": m[1]}
    m = OPENSSH.match(message)
    if not m:
        return None
    method, user, addr, fingerprint = m.groups()
    how = method
    if fingerprint:
        name = key_name(user, fingerprint)
        how = f"key {name} ({fingerprint[7:15]}…)" if name else f"key {fingerprint[7:]}"
    return {"user": user, "addr": addr, "how": how, "id": fingerprint or method}


def send(title, body, priority):
    request = urllib.request.Request(CONF["url"], data=body.encode(), headers={
        "Title": title, "Priority": priority, "Tags": "key"})
    wait = 2
    while True:
        try:
            with urllib.request.urlopen(request, timeout=20):
                return
        except Exception as e:  # never print the address, it holds the token
            print(f"ntfy did not accept the message ({type(e).__name__} {getattr(e, 'code', '')}), "
                  f"trying again in {wait}s", file=sys.stderr, flush=True)
            time.sleep(wait)
            wait = min(wait * 2, 60)


def save(cursor):
    tmp = os.path.join(STATE, "cursor.tmp")
    with open(tmp, "w") as f:
        f.write(cursor)
    os.replace(tmp, os.path.join(STATE, "cursor"))


def main():
    if "--test" in sys.argv:
        with urllib.request.urlopen(urllib.request.Request(CONF["url"], data=b"SSH login alerts are on", headers={
                "Title": HOST, "Tags": "white_check_mark"}), timeout=20):
            return
    try:
        start = ["--after-cursor", open(os.path.join(STATE, "cursor")).read().strip()]
    except OSError:
        start = ["-n", "0"]
    # _UID=0 because any user can write a line that claims to come from sshd
    log = subprocess.Popen(["journalctl", "-f", "-o", "json", *start,
                            "_UID=0", "SYSLOG_IDENTIFIER=sshd", "SYSLOG_IDENTIFIER=sshd-session",
                            "+", "_SYSTEMD_UNIT=tailscaled.service"], stdout=subprocess.PIPE, text=True)
    first, seen = True, {}  # seen: login -> [time of the last message, logins since]
    for line in log.stdout:
        entry = json.loads(line)
        login = parse(entry)
        if login:
            at = int(entry["__REALTIME_TIMESTAMP"]) / 1e6
            quiet = login["user"] in QUIET
            who = (login["user"], login["addr"], login["id"])
            last = seen.get(who)
            if last and at - last[0] < (DAY if quiet else COOL_OFF):
                last[1] += 1
            else:
                body = f"From {login['addr']}\n{login['how']}"
                if last and last[1]:
                    body += f"\n{last[1]} more since the last message"
                if time.time() - at > 120:
                    body += time.strftime("\nLogged in at %d %b %H:%M %Z", time.localtime(at))
                send(f"{HOST}: {login['user']} logged in", body, "low" if quiet else "default")
                seen = {k: v for k, v in seen.items() if at - v[0] < DAY}
                seen[who] = [at, 0]
        if login or first:
            save(entry["__CURSOR"])
            first = False
    sys.exit("journalctl stopped")


main()
PY
chmod 755 /usr/local/sbin/ssh-login-alerts

cat > /etc/systemd/system/ssh-login-alerts.service <<'UNIT'
[Unit]
Description=Send SSH logins to ntfy
After=network-online.target
Wants=network-online.target
StartLimitIntervalSec=0

[Service]
ExecStart=/usr/bin/python3 /usr/local/sbin/ssh-login-alerts
Restart=always
RestartSec=10
StateDirectory=ssh-login-alerts
ProtectSystem=strict
ProtectHome=read-only
PrivateTmp=yes
NoNewPrivileges=yes

[Install]
WantedBy=multi-user.target
UNIT

if ! /usr/bin/python3 /usr/local/sbin/ssh-login-alerts --test < /dev/null 2> /dev/null; then
  echo "This server could not send to ntfy, so nothing was started. Check the address, and that it can reach ntfy." >&2
  exit 1
fi
systemctl daemon-reload
systemctl enable -q ssh-login-alerts
systemctl restart ssh-login-alerts
sleep 2
systemctl is-active -q ssh-login-alerts || { echo "The service did not start: journalctl -u ssh-login-alerts" >&2; exit 1; }
echo "Installed. A test message is on its way."
