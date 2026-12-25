# Cidrio Sid Link (test)

Talk to Sid, Cider's assistant, from the Cidrio iPhone app. Sid keeps running
on your computer. This is experimental: Cider gives plugins no official way to
reach Sid, so the plugin works his window like a person would, and a Cider
update can break it.

## What's in the download

- `plugin/`: the Cider plugin (`plugin.js` and `plugin.yml`).
- `helper/`: a small program that lets your phone reach the plugin.

## Set up (on the computer with Cider)

1. Install [Node.js](https://nodejs.org) if you don't have it.
2. In Cider, open Settings, Extensions, Plugins, then More, Open AppData folder.
   Make `plugins/io.github.dudebeast01.cidrio-sid-link/` and copy the two files
   from `plugin/` into it. Refresh the plugin list and enable **Cidrio Sid Link**.
3. Double-click `helper/Start helper.cmd` (Mac or Linux: `node helper/cidrio-helper.mjs`).
   It shows a six-digit code. If Windows asks about the firewall, allow private networks.
4. In Cider's main menu open **Cidrio Sid Link**, type the code and press Save code.
5. Open Sid, send him one message, then press **Teach Sid** and click his text
   box, his send button and his conversation.
6. On your iPhone open Cidrio, tap the Sid button (top left) and type the code.

Sid's window has to stay open on the computer while you use it from your phone.

## If it doesn't work

Press **Copy report** in the plugin window and send the result. It lists layout
names only, not your chats.

## Privacy

Messages go over your own Wi-Fi without encryption. The helper only answers
devices on the local network that know the code. Close it when you're done.

## Build

`npm install && npm run build && npm test`
