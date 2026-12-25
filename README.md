# Manette

The Task Manager your Mac was missing, written in [Blood](https://blood-lang.org).

![Manette's window: the apps, what each one uses, and what is slowing the Mac down](site/static/window.webp)

See what is slowing your Mac down, end it in one click, and read what every process is in plain words. Free, no account, and nothing about your Mac leaves it.

**[Download](https://github.com/Drdruide/manette/releases/latest/download/Manette.dmg)** for Apple silicon, macOS 15 or later · [manette.bensoussan-labs.com](https://manette.bensoussan-labs.com)

## Build

With [Blood](https://blood-lang.org) 0.0.23:

```sh
git clone https://github.com/Drdruide/manette
manette/scripts/build-blood-app.sh
```

The app is in `blood/`, its site in `site/`.

[MIT](LICENSE)
