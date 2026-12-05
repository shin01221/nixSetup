{ ... }:
{
  flake.modules.nixos.nix-agent =
    {
      homeDir,
      pkgs,
      userName,
      ...
    }:
    let
      flakeRef = "${homeDir}/nixos#${userName}";
      nixosRebuild = "${pkgs.nixos-rebuild}/bin/nixos-rebuild";
      nixEnv = "${pkgs.nix}/bin/nix-env";
      systemProfile = "/nix/var/nix/profiles/system";
    in
    {
      programs.nix-agent = {
        enable = true;

        # Absolute working-tree path, so the wrapper pins NIX_AGENT_FLAKE. The
        # flake attribute is the host key, which is userName here (`shin`),
        # not networking.hostName (`nixos`).
        flake = flakeRef;
      };

      # The rules are written out instead of using
      # `programs.nix-agent.privilegedAutomation`, because that option emits
      # the two flake rules as `--flake /home/shin/nixos#shin`. A bare `#`
      # starts a comment in sudoers, so the pattern is truncated and never
      # matches; `\#` is parsed as a literal `#` and keeps the whole pattern.
      # This keeps the same set: flake dry-activate/switch, rollback, and the
      # generation switch that `generations(action="rollback")` runs as
      # nix-env + switch-to-configuration.
      security.sudo.extraRules = [
        {
          users = [ userName ];
          commands = [
            {
              command = "${nixosRebuild} dry-activate --flake ${homeDir}/nixos\\#${userName}*";
              options = [ "NOPASSWD" ];
            }
            {
              command = "${nixosRebuild} switch --flake ${homeDir}/nixos\\#${userName}*";
              options = [ "NOPASSWD" ];
            }
            {
              command = "${nixosRebuild} switch --rollback";
              options = [ "NOPASSWD" ];
            }
            {
              command = "${nixEnv} -p ${systemProfile} --switch-generation *";
              options = [ "NOPASSWD" ];
            }
            {
              command = "${systemProfile}/bin/switch-to-configuration switch";
              options = [ "NOPASSWD" ];
            }
          ];
        }
      ];
    };
}
