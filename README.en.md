<p align="center"><img src="sito/icona.png" width="112" alt="Largo icon"></p>
<h1 align="center">Largo</h1>
<p align="center">Free up space on your iPhone. No price, no subscription, open source.</p>
<p align="center"><a href="README.md">Italiano</a></p>
<p align="center"><img src="docs/schermate/largo.webp" width="860" alt="The photos to review, a photo to delete or keep, the summary before deleting and what takes up space"></p>

Swipe through your photos: left deletes, right keeps. Before anything goes you see all of it, and you can change your mind.

The app itself is in Italian for now.

## What it finds

| | |
|---|---|
| **Photos** | Duplicates, near-identical shots, blurry photos, screenshots you no longer need |
| **Videos** | The heaviest first: delete them, trim them or compress them |
| **Gmail** | Newsletters, expired codes and heavy attachments, grouped by sender |
| **Google Drive** | Files that are duplicated, large or untouched for years |
| **Files** | The folders you choose, iCloud Drive included |
| **Contacts** | Repeated cards, merged after saving a copy |

No app can empty "Recently Deleted" or the storage of other apps: iOS forbids it. Largo tells you where to do it.

## Installing it

Largo is not on the App Store: you install it from a computer with [iloader](https://iloader.app). You need an iPhone on iOS 27, the cable and an Apple ID, a free one works.

1. Download `Largo.ipa` from the [latest release](https://github.com/GabryOsas/Largo/releases/latest).
2. Connect the iPhone, open iloader, sign in with your Apple ID and choose **Import IPA**.
3. On the iPhone go to Settings, General, VPN & Device Management and trust your Apple ID.

With a free Apple ID the app lasts seven days, then you install it again on top: your choices stay. The full guide, [Gmail and Drive](https://gabryosas.github.io/Largo/en/gmail/) included, is [on the site](https://gabryosas.github.io/Largo/en/).

## Your data

- Photos are analysed on the phone. Largo has no server, no ads and no sign-up.
- Every deletion goes through a summary, then through the confirmation of iOS. Photos stay in Recently Deleted for 30 days.
- Mail and files on Google only go to the Trash, never deleted for good. The text of your mail is not read.

## Building it

SwiftUI, no third-party libraries. The code of version 2 is in the [`largo-2`](https://github.com/GabryOsas/Largo/tree/largo-2) branch. On a Mac with Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen): `cd app && xcodegen`, then open `Largo.xcodeproj`. Without a Mac, a copy of this repo is enough: the **Largo iOS** job in GitHub Actions prepares the file for the iPhone. The tests of the core run anywhere Swift does, with `swift test` inside `nucleo/`.

Names and comments in the code are in Italian. The folders are listed in the [Italian page](README.md#comè-fatta).

**Something wrong?** [Report it here](https://github.com/GabryOsas/Largo/issues): iPhone model, iOS version and what you were doing.

## Licence

[MIT](LICENSE). The [Anybody](sito/Anybody-OFL.txt) typeface is under the SIL Open Font License. Gmail and Google Drive are trademarks of Google, which has nothing to do with Largo.
