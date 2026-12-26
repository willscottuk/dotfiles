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

List the other machines in `~/.config/dotfiles-hosts`, one ssh name per line, then run:

```shell
dotfiles-sync --check   # what is waiting
dotfiles-sync           # pull and apply, here and on every host
```

A file you edited by hand on a machine is left alone and reported. Machines without chezmoi need `install.sh` first.

To retire an SSH key everywhere, move it from `setup/authorized_keys` to `setup/authorized_keys.revoked`. Then run `setup/sudo-ssh.sh` on each server, because sudo keeps its own copy.

## sudo with your SSH key

`install.sh` sets this up on Debian and Ubuntu. To set it up or refresh the accepted keys on an existing server, connect with your key forwarded and run:

```shell
~/.local/share/chezmoi/setup/sudo-ssh.sh
```

Your key is only forwarded to servers you name in `~/.ssh/config` on the machine you connect from. While you are connected, root on that server can use your forwarded key, so list only servers you trust:

```
Host server1 server2
  ForwardAgent yes
```

## Inspiration

[`chimurai`](https://github.com/chimurai/dotfiles)
