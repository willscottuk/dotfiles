#!/bin/bash
# Lets sudo accept your forwarded SSH key instead of a password (Debian/Ubuntu).
# Safe to run again: it also moves older setups to the root-owned key file.
#
# The keys sudo accepts are copied to a file only root can change. Pointing sudo
# at ~/.ssh/authorized_keys would give root to every key that may log in, and to
# anything able to write to that file.
set -euo pipefail

[ "$(uname)" = "Linux" ] || exit 0
if ! command -v apt-get > /dev/null; then
  echo "sudo by SSH key: this script only knows Debian and Ubuntu. Nothing changed."
  exit 0
fi

keys_from="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/authorized_keys"
keys_to=/etc/ssh/sudo_authorized_keys
pam=/etc/pam.d/sudo
ssh-keygen -l -f "$keys_from" > /dev/null # stop here if the key file is broken

if ! dpkg -s libpam-ssh-agent-auth &> /dev/null; then
  sudo apt-get update
  sudo apt-get install -y libpam-ssh-agent-auth
fi

tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
echo 'Defaults env_keep += "SSH_AUTH_SOCK"' > "$tmp"
sudo visudo -cqf "$tmp"
sudo install -m 440 -o root -g root "$tmp" /etc/sudoers.d/ssh-auth-sock
if sudo test -e "$keys_to" && ! sudo cmp -s "$keys_from" "$keys_to"; then
  sudo cp -p "$keys_to" "$keys_to.bak-$(date +%Y%m%d%H%M%S)"
  echo "Kept the previous $keys_to next to it, as .bak-*"
fi
sudo install -m 644 -o root -g root "$keys_from" "$keys_to"

line="auth sufficient pam_ssh_agent_auth.so file=$keys_to"
if grep -qE "^[^#]*pam_ssh_agent_auth\.so.*file=$keys_to( |\$)" "$pam"; then
  : # already uses this list; leave a hand-tuned line as it is
elif grep -qE '^[^#]*pam_ssh_agent_auth\.so' "$pam"; then
  sudo sed -i -E "s|^[^#]*pam_ssh_agent_auth\.so.*|$line|" "$pam"
else
  # Before the first auth or @include line (Ubuntu uses @include common-auth)
  sudo sed -i "0,/^auth\|^@include/s||$line\n&|" "$pam"
fi
grep -qE "^[^#]*pam_ssh_agent_auth\.so.*file=$keys_to( |\$)" "$pam" || { echo "Could not set up $pam" >&2; exit 1; }
echo "sudo now accepts the SSH keys in $keys_to"
