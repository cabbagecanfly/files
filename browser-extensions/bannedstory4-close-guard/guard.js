(() => {
  "use strict";

  // Browser-native close/reload/navigation protection.
  // Modern browsers only display the confirmation dialog after a real
  // user interaction has occurred on the page; extensions cannot bypass
  // that browser security requirement.
  window.addEventListener(
    "beforeunload",
    (event) => {
      event.preventDefault();
      event.returnValue = true;
    },
    true,
  );

  // Prevent the common keyboard reload shortcuts outright while the page
  // has focus. Other unloads (tab close button, Ctrl+W, toolbar reload,
  // navigation, window close, etc.) fall through to beforeunload above.
  window.addEventListener(
    "keydown",
    (event) => {
      const key = typeof event.key === "string" ? event.key.toLowerCase() : "";
      const reloadShortcut =
        event.key === "F5" ||
        ((event.ctrlKey || event.metaKey) && key === "r");

      if (reloadShortcut) {
        event.preventDefault();
        event.stopImmediatePropagation();
      }
    },
    true,
  );
})();
