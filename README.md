# Desk Cat for Mac

A randomly made cat that walks over whatever you have open. Clicks go straight through it.

## Download

[Download Desk Cat for Mac (ZIP)](https://github.com/michaelyblackwell-sys/desk-cat/raw/refs/heads/main/Downloads/Desk%20Cat.zip). Supports macOS 15 or later, Apple silicon and Intel. The app is not notarized by Apple. See [installation instructions](How%20to%20open%20Desk%20Cat.txt).

## Source

- `Source/main.swift` is the app: a see-through window, the menus, and where windows and desktop icons are.
- `Source/page.html` is the cat itself.
- `make-app.sh` builds the app for Apple and Intel Macs and zips it. GitHub runs it on one of its Macs ("Build the app", under Actions), opens the app there, takes pictures of the screen and puts the zip on the `built` branch.

The font is Nunito, under the SIL Open Font License.
