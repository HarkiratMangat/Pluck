# Security

**Reporting a problem.** Please don't open a public issue. Use [Report a vulnerability](https://github.com/HarkiratMangat/Pluck/security/advisories/new) on GitHub, which only the maintainer can see. Say what you found and how to repeat it.

Fixes go into the latest version. Older ones aren't updated.

## What Pluck can see, and what it does with it

More in [PRIVACY.md](PRIVACY.md).

| | |
|---|---|
| The screen | only while you are selecting, or when you ask for the last area again. macOS asks for your permission first |
| Pictures of the screen | kept in memory until the text is read, never written to disk or sent anywhere |
| Text you copied | your clipboard, and a history file encrypted with a key in your keychain. Text that looks like a password, key, card number or one-time code is left out |
| The internet | one request to GitHub when you press Check for Updates, and the download if you accept it |

## Updates

A release is installed only if its checksum matches the one GitHub lists, it is signed with the same certificate as the copy you have, and it is the version you chose. You can go back one version if an update breaks something, and no further. Pluck warns you if that reopens a security hole.

## Limits worth knowing

- Pluck is signed with a free certificate, not one from Apple. macOS can't vouch for it, so download it only from this repository.
- Because of that certificate, macOS can't tie the bundled ONNX Runtime library to Pluck, and one check that normally does this is turned off. Everything else in the hardened runtime is on.
- The history key is held by a helper that answers only to Pluck. Someone who controls your logged-in Mac could still get at it.
