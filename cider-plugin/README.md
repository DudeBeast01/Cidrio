# Cidrio DJ (test)

Cidrio's AI DJ inside Cider 4.1 or later, with its sparkle marks shared with the
iPhone app.

## Install

1. In Cider open Settings, Extensions, then Open AppData folder. Make
   `plugins/io.github.dudebeast01.cidrio-dj/` and copy `plugin.js` and
   `plugin.yml` from the download's `plugin/` folder into it.
2. Refresh extensions and enable **Cidrio DJ**. Remove the old Cidrio Sid Link
   folder if you have it.
3. Press the ✨ button in Cider's top bar (or **Cidrio DJ** in the main menu),
   choose Claude, ChatGPT or Gemini, and enter your own API key. Gemini has a
   free tier. The first mix makes Cider ask you to allow Cidrio DJ.

## Share marks with the iPhone (optional)

1. Install [Node.js](https://nodejs.org), then run `helper/Start helper.cmd` and
   leave it open. It shows a six-digit code.
2. Enter the code in Cidrio DJ under "Share marks with your iPhone".
3. Enter it on the iPhone in Cidrio, Settings, "AI DJ in Cider".

## Good to know

- Both sides show a mark on the song that is playing. The iPhone also marks
  songs in its queue; Cider's own queue is not marked.
- API keys made in Cider stay in Cider's plugin settings, unencrypted. Keys on
  the iPhone stay in the iPhone's Keychain. They are not shared.
- **Apple AI (on your iPhone)** needs no key. It needs the helper, an iPhone
  with Apple Intelligence, and Cidrio open on the screen while it picks.
- Marks cross your Wi-Fi unencrypted. The helper only answers the local network
  and needs the code.

## Build

`npm install && npm run build && npm test`
