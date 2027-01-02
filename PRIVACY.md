# Privacy

Pluck reads text on your Mac. It has no account, no analytics, no ads and no server.

**Pluck is private and runs entirely on your Mac. It doesn't track you or what you do. It only goes online when you choose to update or download extra models.**

This is every time that Pluck goes online:

| When | What it does | Who sees the request |
|---|---|---|
| You press **Check** or **Go Back** under Settings, Updates, or **Check for Updates** in the menu | gets the list of releases, and one of them if you choose to install it | GitHub |
| Once a week, only if you turn on **Check once a week** (it is off) | gets the list of releases, and shows you a new one | GitHub |
| You press **Download** beside **Better handwriting** or **Formulas** | gets that reader | Hugging Face or GitHub |
| You type `pluck update` or `pluck models get` in Terminal | the same as those buttons | GitHub or Hugging Face |

They see such a request the way they see any visit to their site, your internet address included. Pluck adds nothing about you, your Mac or your text. While Pluck is **Off the grid**, a button in Settings, About, none of this can happen.

The formula reader is optional. If you press Download beside Formulas under Settings, Text, Pluck gets three files (59 MB) from its own page on GitHub, checks that they are exactly the ones it was tested with, and reads formulas with them on your Mac.

The extra reader is optional. If you press Download under Settings, Text, Pluck gets two files (1.8 GB) from its makers' page on Hugging Face, which sees that request like any visit too. Pluck checks that they are exactly the files it was tested with. Your pictures are never sent anywhere: the reader comes to your Mac and runs there, in a helper that is built without any networking.

**What stays on your Mac**

| | |
|---|---|
| Pictures of the screen | in memory while the text is read, then gone. Never written to disk |
| Help from macOS | where Pluck is unsure, the reader built into macOS looks at the same picture, on your Mac and in memory |
| Your wallpaper | its file is read for the colours behind Pluck's windows. A small, blurred copy stays in memory |
| Photos and scans from your iPhone or iPad | macOS brings them over. Pluck reads them in memory and never writes them to disk |
| Copied text | on your clipboard |
| History | the last 50 captures, encrypted with a key in your keychain. You choose how many, for how long, or none |
| Emoji table | small pictures of your Mac's own emoji, to compare with. Nothing of yours is in it |
| Settings | in the usual place for app settings. Phrases you block are encrypted like history. Find and replace rules are ordinary settings and are not |

**What history skips by itself:** text that looks like a password, an access key, a card or bank account number, or a one-time code. These are guesses and can miss. You can also skip apps and phrases, or capture once without saving (hold Option in the menu, or set a shortcut).

**What the encryption is for:** it keeps your history unreadable to other apps, to backups and to anyone who copies the file. It doesn't protect against someone using your Mac while you're logged in, who can simply open Pluck.

**Screen recording:** macOS uses this name for any app that takes a picture of the screen. Pluck takes one when you select an area, and only of that area. With **Freeze the screen while selecting** turned on, it takes the whole screen for as long as you're selecting.

**Accessibility:** only if you want **exact text from apps** or **Capture and Paste**. For the first, the welcome asks, and Not Now turns it off. For the second, macOS asks when you give it a shortcut. macOS uses this name for apps that may look inside other apps, and it allows far more than Pluck does with it. While you make a capture, Pluck asks the apps under your selection for the text they show there, uses it to correct what it read, and forgets it. Password fields are skipped. It never clicks, and types one thing only: ⌘V, right after a capture you started with Capture and Paste, in the app you were in. For exact text it changes one thing: Chrome, and apps built like it, share their text only when told that something reads it, so Pluck switches that on when you capture from them, and off again five minutes after the last capture, or when it quits. Turn the switch off and Pluck stops asking; you can take the permission back in System Settings.

**In Terminal**, the command `pluck` talks to the open app over a file that only your own account can use, never over a network. Pluck shows your history and your blocked phrases there only after Touch ID or your password, and for ten minutes at most, in that one window. `pluck capture` uses Pluck's screen recording, and you always select the area yourself. `pluck capture --last` needs no selecting, so macOS asks for your permission for Terminal first. Files you save with the command are ordinary files.

**Exported settings** are a plain file that includes your blocked phrases and find and replace rules, so keep it somewhere safe. History and keys are never in it.

**The extra reader** lies in `~/Library/Application Support/Pluck/Extra reader`. Remove, in Settings, Text, deletes it.

**To remove everything:** press Clear in Settings, History, then delete Pluck, the `Pluck` folder in `~/Library/Application Support`, and the "Pluck history" item in Keychain Access.

**The reading library:** Pluck uses Microsoft's ONNX Runtime. The ready-made version reports usage to Microsoft, so Pluck builds its own from source with that code left out, and a release that contains the reporting address is refused by [release.sh](scripts/release.sh).

You don't have to take this on trust. The code is here, and only two files use the network: [Updater.swift](Sources/Pluck/Updates/Updater.swift) and [ReaderDownload.swift](Sources/Pluck/Updates/ReaderDownload.swift).
