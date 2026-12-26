BannedStory 4 Close Guard v1.0.0

Purpose
-------
Protects https://bannedstory4.com/ against accidental tab/window closing,
refreshing, or navigation by enabling the browser's native "Leave site?"
confirmation after you have interacted with the page.

Privacy / permissions
---------------------
- No Chrome API permissions are requested.
- No browsing-history permission.
- No tabs permission.
- No storage permission.
- No analytics, network requests, or remote code.
- The content script is limited to bannedstory4.com and www.bannedstory4.com.

Important browser limitation
----------------------------
Chrome, Edge, Firefox, and other modern browsers require a real user gesture
("sticky activation") before they will display a beforeunload confirmation.
No normal extension can silently manufacture that trusted interaction.
For an image editor this is usually fine, because editing itself is interaction.

Install in Chrome / Edge / Brave / other Chromium browsers
----------------------------------------------------------
1. Extract this ZIP to a permanent folder. Do not delete that folder later.
2. Open chrome://extensions (Edge: edge://extensions).
3. Enable Developer mode.
4. Click "Load unpacked".
5. Select the folder containing manifest.json.
6. Visit https://bannedstory4.com/ and use the editor normally.

No configuration is required after installation.

Quick test
----------
1. Open BannedStory 4.
2. Click or interact with the editor.
3. Press Ctrl+W or click the tab X.
4. The browser should show its native confirmation dialog.
5. Choose Cancel to remain on the page.

Note: Ctrl+R / Cmd+R and F5 are blocked directly while the webpage has focus.
