// Live reload for the Noctalia Zen Browser theme.
//
// Noctalia renders the Matugen palette into
// $XDG_CACHE_HOME/noctalia/zen-browser/*.css whenever the theme changes.
// Register both files as user sheets and re-register them when their
// mtime/size changes so Zen repaints without a restart.
//
// Evaluated from noctalia-live-reload.cfg injected into the unwrapped Zen
// package in home/_zen/default.nix. The accompanying defaults/pref file
// disables autoconfig sandboxing so Services, ChromeUtils and
// nsIStyleSheetService are available.
(cacheDir) => {
  const POLL_MS = 1000;

  const { setInterval } = ChromeUtils.importESModule(
    "resource://gre/modules/Timer.sys.mjs"
  );
  const sss = Cc["@mozilla.org/content/style-sheet-service;1"].getService(
    Ci.nsIStyleSheetService
  );

  const makeFile = path => {
    const file = Cc["@mozilla.org/file/local;1"].createInstance(Ci.nsIFile);
    file.initWithPath(path);
    return file;
  };

  const sheets = [
    {
      file: makeFile(`${cacheDir}/zen-userChrome.css`),
      // Chrome UI rules must not leak into web content: selectors such as
      // `dialog`, `.text-link` and `#urlbar` are generic enough to match pages.
      wrap: css => `@-moz-document url-prefix("chrome://") {\n${css}\n}`,
    },
    {
      file: makeFile(`${cacheDir}/zen-userContent.css`),
      // Content rules are already scoped by @-moz-document for about: pages;
      // the few global rules only touch selection and form accent colors.
      wrap: css => css,
    },
  ];

  const poll = sheet => {
    const file = sheet.file.clone();
    let key;
    let css;
    try {
      if (!file.exists()) {
        sheet.key = null;
        return;
      }
      key = `${file.lastModifiedTime}:${file.fileSize}`;
      if (key === sheet.key) return;
      css = Cu.readUTF8File(file);
    } catch (e) {
      // Missing or mid-write file during a theme switch: retry next tick.
      sheet.key = null;
      return;
    }

    sheet.key = key;
    if (!css.trim() || css === sheet.css) return;

    try {
      const uri = Services.io.newURI(
        "data:text/css;charset=utf-8," +
          encodeURIComponent(sheet.wrap(css))
      );
      sss.loadAndRegisterSheet(uri, sss.USER_SHEET);
      if (sheet.uri && sss.sheetRegistered(sheet.uri, sss.USER_SHEET)) {
        sss.unregisterSheet(sheet.uri, sss.USER_SHEET);
      }
      sheet.uri = uri;
      sheet.css = css;
    } catch (e) {
      Cu.reportError(`Noctalia Zen live reload failed: ${e}`);
    }
  };

  const start = () => {
    Services.obs.removeObserver(start, "final-ui-startup");
    for (const sheet of sheets) {
      poll(sheet);
      setInterval(() => poll(sheet), POLL_MS);
    }
  };

  Services.obs.addObserver(start, "final-ui-startup");
}
