# tape

Records your terminal, with notes and screenshots, and turns it into a report.

```sh
tape rec fix-server            # starts a recording; "exit" ends it
tape note restarted nginx      # inside a recording: saves a note
tape shot                      # inside a recording: takes a screenshot
tape play fix-server           # plays it back
tape export fix-server html    # one web page with a player, notes and screenshots
tape export fix-server pdf     # the same, without the player
```

## Install

You need Linux, [Zig](https://ziglang.org/download/) 0.17.1 and the X11 and PNG libraries. On Debian, Ubuntu or Mint:

```sh
sudo apt install pkg-config libx11-dev libpng-dev
```

Then:

```sh
git clone https://github.com/glgaspar/tape.git
cd tape
./install.sh
```

This puts `tape` in `~/.local/bin`. To use another place, run `PREFIX=/some/folder ./install.sh`. The first build can take a few minutes.

To update, run `git pull` and `./install.sh` again. To uninstall, delete `~/.local/bin/tape`. Your recordings stay in `~/.tape`.

## Screenshots

- `tape shot` hides the terminal, takes a picture of the whole screen and brings the terminal back.
- `tape shot 5` waits 5 seconds and doesn't touch your windows. Use it to capture an open menu, for example.

Screenshots only work on X11, not Wayland.

## Files

Each recording is a folder in `~/.tape`:

```
~/.tape/fix-server/
  session.cast    the recording, in asciicast v2 format
  00083.txt       a note, 83 seconds into the recording
  00140.png       a screenshot
```

To delete a recording, delete its folder. Reports are saved in the folder you're in.

`tape` never overwrites a recording or a report.

## Before you share a report

**A report contains everything that appeared in the terminal, and its screenshots show your whole screen. Read it first.**

What you type isn't recorded, so hidden passwords stay out. Anything shown on the screen is saved, including secrets in a command or a file you open.

## Limits

- Exporting to PDF needs Chrome, Chromium or Brave. Only Chrome has been tested.
- `tape play` shortens pauses to 2 seconds and ignores changes to the window size. The web page keeps the original timing.

## Credits

Reports use [asciinema-player](https://github.com/asciinema/asciinema-player), under the [Apache 2.0 license](src/report/PLAYER-LICENSE).
