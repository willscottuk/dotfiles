# willscottuk/dotfiles

dotfiles, managed with [`chezmoi`](https://github.com/twpayne/chezmoi).

## Install

This'll install Homebrew and chezmoi. After installation `chezmoi` will be initialized.

```shell
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/willscottuk/dotfiles/main/install.sh)"
```

## Manual install

Prerequisite: Homebrew & chezmoi

```shell
# Setup
chezmoi init https://github.com/willscottuk/dotfiles.git

# Configure ~/.config/chezmoi/chezmoi.toml
chezmoi init
```

## Update every machine

The other machines are listed in `~/.config/dotfiles-hosts`, one ssh name per line.

```shell
dotfiles-sync --check   # what is waiting
dotfiles-sync           # pull and apply, here and on every host
dotfiles-sync --add NAME   # add a new server to the list
```

A file you edited by hand on a machine is left alone and reported. Machines without chezmoi need `install.sh` first.

To retire an SSH key everywhere, move it from `setup/authorized_keys` to `setup/authorized_keys.revoked`. Then run `setup/sudo-ssh.sh` on each server, because sudo keeps its own copy.

## sudo with your SSH key

`install.sh` sets this up on Debian and Ubuntu. To set it up or refresh the accepted keys on an existing server, connect with your key forwarded and run:

```shell
~/.local/share/chezmoi/setup/sudo-ssh.sh
```

Your key is only forwarded to the servers in `~/.config/dotfiles-hosts`; `dotfiles-sync` writes that into your ssh config. While you are connected, root on that server can use your forwarded key, so list only servers you trust.

## SSH login alerts

`setup/ssh-login-alerts.sh` sends an ntfy message for successful SSH logins. Repeats from the same account, address and key within 15 minutes are counted in the next message instead. Run it on your Mac: it installs on every listed server, or on the ones you name, and asks for the ntfy server, topic and token.

## Inspiration

[`chimurai`](https://github.com/chimurai/dotfiles)
