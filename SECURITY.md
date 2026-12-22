# Security

**Reporting a problem.** Please don't open a public issue. Use [Report a vulnerability](https://github.com/HarkiratMangat/Pluck/security/advisories/new) on GitHub, which only the maintainer can see. Say what you found and how to repeat it.

Fixes go into the latest version. Older ones aren't updated.

## What Pluck can see, and what it does with it

| | |
|---|---|
| The screen | only while you are selecting, or when you ask for the last area again. macOS asks for your permission first |
| Pictures of the screen | kept in memory until the text is read, never written to disk or sent anywhere |
| Text you copied | your clipboard, and a history file on this Mac that isn't encrypted. Settings can shorten, clear or turn it off |
| The internet | one request to GitHub when you press Check for Updates, and the download if you accept it |

An update is installed only if its checksum matches the one GitHub lists, it is signed with the same certificate as the copy you have, and it is newer.
