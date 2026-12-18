# dotfiles

![showcase](./docs/images/showcase.webp)

## Requirements

- Arch Linux

## Install

```bash
git clone git@github.com:fcasibu/.dotfiles.git
cd .dotfiles
./install.sh
```

The installer runs a full Arch upgrade with `pacman -Syu`. It checks for
dotfile conflicts first and stops if it finds any. To back up conflicting
files and symlinks automatically, run:

```sh
BACKUP_CONFLICTS=1 ./install.sh
```

Backups are saved under `~/.dotfiles-backup.*`. Conflicting directories and
symlinks to directories need to be resolved manually.
