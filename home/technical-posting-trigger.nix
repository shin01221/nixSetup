{ ... }:
{
  flake.modules.homeManager.technicalPostingTrigger =
    {
      lib,
      pkgs,
      homeDir,
      userName,
      ...
    }:
    let
      # The trigger script stays canonical in the technical-posting repo:
      # it resolves agenix secrets, state, and the `opencode run` cwd
      # relative to that repo root, so the service points at it directly
      # instead of duplicating a copy under pkgs/scripts.
      repoDir = "${homeDir}/Projects/technical-posting-automation";
    in
    {
      # User service (systemd --user) instead of a system unit: runs as
      # ${userName} with their session environment, so it can decrypt
      # secrets/telegram-bot-token.age with ~/.ssh/agenix_shin and spawn
      # `opencode run` for /post and /engage without any root involvement.
      # Manage with `systemctl --user status technical-posting-trigger`
      # (logs: `journalctl --user -u technical-posting-trigger`).
      # Needs linger (`loginctl enable-linger ${userName}`) to start at
      # boot instead of at first login.
      systemd.user.services.technical-posting-trigger = {
        Unit = {
          Description = "Technical posting Telegram trigger (/post, /engage, /status)";
          After = [ "network-online.target" ];
          Wants = [ "network-online.target" ];
        };

        Service = {
          Type = "simple";
          WorkingDirectory = repoDir;
          ExecStart = "${lib.getExe pkgs.python3} scripts/telegram-trigger.py";
          Restart = "on-failure";
          RestartSec = 10;
          Environment = [
            "HOME=${homeDir}"
            # The script shells out to `agenix` (decrypt) and `opencode run`
            # (spawned posting runs inherit this PATH too).
            "PATH=${homeDir}/.nix-profile/bin:/etc/profiles/per-user/${userName}/bin:/run/current-system/sw/bin:/usr/bin:/bin"
          ];
        };

        Install.WantedBy = [ "default.target" ];
      };
    };
}
