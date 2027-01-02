# Allies

A private address book for the people you want to stay in touch with. Mac only. Everything stays on your Mac: no account, no server, no tracking.

Get it from the [newest release](https://github.com/taniaque/cram/releases/latest). It needs a Mac with Apple silicon (M1 or later) and macOS 14 or later. [The Allies guide](docs/GUIDE.md) explains installation and everyday use.

All people in this repository are made up.

## Build

`scripts/build-mac.sh` builds the app on a Mac with Xcode 26. `swift test --package-path Packages/AlliesCore` runs the logic tests on Mac or Linux.

## Before you commit

Run `tools/guard/install.sh <folder outside the repo>` once per clone. It blocks commits and pushes that contain keys, contact files or a personal email address.
