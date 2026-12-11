# Opening Koppsa the first time

For the website's guide page (screen 53). Koppsa is free and is not sold through the App Store, so macOS has not
checked it the way it checks App Store apps. The first time you open it, macOS stops it once and asks you to confirm
in System Settings. It takes about ten seconds and only happens once; after that Koppsa opens like any other app.

## Install

1. Open `Koppsa-1.0.0.dmg` from your Downloads folder.
2. Drag Koppsa onto the Applications folder in the window that opens.
3. Eject the disk image (the eject button next to “Koppsa” in the Finder sidebar). You can then delete the
   `.dmg` file.

## macOS 15 Sequoia, macOS 26 and later

1. Open Koppsa from your Applications folder (or Launchpad, or Spotlight).
2. macOS shows **“Koppsa” Not Opened** with the text "Apple could not verify “Koppsa” is free of malware that may harm
   your Mac or compromise your privacy." Click **Done**. Do not click Move to Trash.
3. Open the Apple menu, choose **System Settings**, then click **Privacy & Security** in the sidebar.
4. Scroll down to the **Security** section. It says **“Koppsa” was blocked to protect your Mac.** Click
   **Open Anyway** next to it.
5. macOS asks **Open “Koppsa”?** Click **Open Anyway**, then enter your Mac's password or use Touch ID.

Koppsa opens. From now on it opens normally.

The Open Anyway button stays in Privacy & Security for about an hour after step 2. If it is not there, open Koppsa
again (step 1) and go back to System Settings.

On these versions, Control-clicking the app and choosing Open no longer skips this; use System Settings as above.

## macOS 14 Sonoma

1. Open Koppsa from your Applications folder.
2. macOS says **“Koppsa” can’t be opened because Apple cannot check it for malicious software.** Click **OK**.
3. Open the Apple menu, choose **System Settings**, then click **Privacy & Security** in the sidebar.
4. Scroll down to the **Security** section. It says **“Koppsa” was blocked from use because it is not from an
   identified developer.** Click **Open Anyway**, then enter your Mac's password or use Touch ID.
5. macOS asks whether you are sure you want to open it. Click **Open**.

Shortcut on macOS 14: in the Applications folder, Control-click (or right-click) Koppsa, choose **Open**, then click
**Open** in the dialog.

## If something goes wrong

- **"Koppsa is damaged and can't be opened."** The download did not finish. Delete Koppsa from Applications,
  download the disk image again and repeat the steps.
- **No Open Anyway button.** Open Koppsa once more so macOS blocks it again, then look in Privacy & Security
  straight away.
- **Your palettes.** Updating Koppsa the same way (drag the new version into Applications and replace the old one)
  keeps every palette where it is.

## Sources of the wording

- macOS 26 and later: the dialog and System Settings texts above were read from the string tables of macOS 27.0.1 on
  the build Mac (CoreServicesUIAgent: "Q_HEADLINE_SUNFISH_NOT_VERIFIED", "Q_DETAIL_CASPIAN_UNVERIFIED",
  "Q_BUTTON_DONE", "Q_HEADLINE_SUNFISH_NOT_VERIFIED_ALLOW", "OPEN_ANYWAY_BUTTON"; Privacy & Security:
  "“%@” was blocked to protect your Mac.", "Open Anyway"), without opening a window. macOS 15 uses the same flow.
- macOS 14: Sonoma's wording as Apple documents it for opening an app from an unidentified developer; it was not
  read from a macOS 14 Mac (the build Mac runs 27.0.1, whose tables no longer have these strings). Check it on a
  macOS 14 Mac before the page goes live.
