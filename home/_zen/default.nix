{ self, inputs, lib, pkgs, config, ... }:
let
  # {programs.zen-browser.package} is a wrapper around a symlink to the
  # unwrapped binary, so Gecko resolves GRE from the unwrapped store path.
  # Autoconfig therefore has to live in the unwrapped derivation. Use custom
  # filenames so wrapFirefox's own autoconfig.js/mozilla.cfg do not collide
  # with the symlinked files.
  autoconfigPrefs = pkgs.writeText "zen-noctalia-autoconfig.js" ''
    pref("general.config.filename", "noctalia-live-reload.cfg");
    pref("general.config.obscure_value", 0);
    pref("general.config.sandbox_enabled", false);
  '';

  cacheDir = "${config.xdg.cacheHome}/noctalia/zen-browser";

  autoconfigCfg = pkgs.writeText "noctalia-live-reload.cfg" ''
    // First line must be a comment
    (${builtins.readFile ./live-reload.js})(${builtins.toJSON cacheDir});
  '';
in
{
  imports = [ inputs.zen-browser.homeModules.beta ];

  programs.zen-browser = {
            enable = true;
            policies = import ./policies.nix { inherit lib config pkgs; };
            # Passing unwrappedPackage bypasses the Zen module's own policy
            # injection, so recreate it here and inject live-reload autoconfig
            # into the derivation Gecko actually runs.
            unwrappedPackage = (inputs.zen-browser.packages.${pkgs.stdenv.hostPlatform.system}."beta-unwrapped".override {
              inherit (config.programs.zen-browser) policies enablePrivateDesktopEntry;
            }).overrideAttrs (old: {
              postInstall = (old.postInstall or "") + ''
                for libdir in "$out"/lib/zen-bin-*; do
                  chmod u+w "$libdir" "$libdir/defaults/pref"
                  install -Dm644 ${autoconfigPrefs} "$libdir/defaults/pref/zz-noctalia-autoconfig.js"
                  install -Dm644 ${autoconfigCfg} "$libdir/noctalia-live-reload.cfg"
                done
              '';
            });
            languagePacks = [
              "en-GB"
              "en-US"
            ];
            profiles = {
              default = {
                id = 0;
                name = "default";
                isDefault = true;
                settings = import ./settings.nix { inherit self lib config pkgs; };
                bookmarks = import ./bookmarks.nix;
                search = import ./search.nix { inherit self pkgs; };
                mods = [
                  "f7c71d9a-bce2-420f-ae44-a64bd92975ab" # Better Unloaded Tabs
                  "b51ff956-6aea-47ab-80c7-d6c047c0d510" # Disable Status Bar
                  "c6813222-6571-4ba6-8faf-58f3343324f6" # Disable Rounded Corners
                  "4ab93b88-151c-451b-a1b7-a1e0e28fa7f8" # No Sidebar Scrollbar
                  "e122b5d9-d385-4bf8-9971-e137809097d0" # No Top Sites
                  "642854b5-88b4-4c40-b256-e035532109df" # Transparent Zen
                  "72f8f48d-86b9-4487-acea-eb4977b18f21" # Better CtrlTab Panel
                ];
                userChrome = builtins.readFile ./themes/userChrome.css;
                userContent = builtins.readFile ./themes/userContent.css;
                extraConfig = ''
                  ${builtins.readFile "${inputs.betterfox}/Fastfox.js"}
                  ${builtins.readFile "${inputs.betterfox}/Peskyfox.js"}
                  ${builtins.readFile "${inputs.betterfox}/Securefox.js"}
                  ${builtins.readFile "${inputs.betterfox}/Smoothfox.js"}
                  lockPref("extensions.formautofill.addresses.enabled", false);
                  lockPref("extensions.formautofill.creditCards.enabled", false);
                  lockPref("dom.security.https_only_mode_pbm", true);
                  lockPref("dom.security.https_only_mode_error_page_user_suggestions", true);
                  lockPref("browser.firefox-view.feature-tour", "{\"screen\":\"\",\"complete\":true}");
                  lockPref("identity.fxaccounts.enabled", false);
                  lockPref("browser.tabs.firefox-view-next", false);
                  lockPref("privacy.sanitize.sanitizeOnShutdown", false);
                  lockPref("privacy.clearOnShutdown.cache", true);
                  lockPref("privacy.clearOnShutdown.cookies", false);
                  lockPref("privacy.clearOnShutdown.offlineApps", false);
                  lockPref("browser.sessionstore.privacy_level", 0);
                  lockPref("floorp.browser.sidebar.enable", false);
                  lockPref("geo.enabled", false);
                  lockPref("media.navigator.enabled", false);
                  lockPref("dom.event.clipboardevents.enabled", false);
                  lockPref("dom.event.contextmenu.enabled", false);
                  lockPref("dom.battery.enabled", false);
                  lockPref("extensions.enabledScopes", 15);
                  lockPref("extensions.autoDisableScopes", 0);
                  lockPref("browser.newtabpage.activity-stream.floorp.newtab.imagecredit.hide", true);
                  lockPref("browser.newtabpage.activity-stream.floorp.newtab.releasenote.hide", true);
                  lockPref("browser.search.separatePrivateDefault", true);
                '';
              };
            };
          };
}
