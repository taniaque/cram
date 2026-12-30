# Cram

A calm, private address book for the people you want to stay in touch with. Mac only. Everything stays on your Mac: no account, no server, no tracking.

In development. All people in this repository are made up. Read [the Cram guide](docs/GUIDE.md) for installation and everyday use.

## Build

`scripts/build-mac.sh` builds the app on a Mac with Xcode 26. `swift test --package-path Packages/CramCore` runs the logic tests on Mac or Linux.

## Before you commit

Run `tools/guard/install.sh <folder outside the repo>` once per clone. It blocks commits and pushes that contain keys, contact files or a personal email address.
