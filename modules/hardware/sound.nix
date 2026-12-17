{ ... }:
{
  flake.modules.nixos.sound =
    {
      lib,
      pkgs,
      config,
      options,
      ...
    }:
    let
      inherit (lib.modules) mkForce;
    in
    {
      config = lib.mkMerge [
        {
          security.rtkit.enable = true;
          services.pulseaudio.enable = mkForce false;

          services.pipewire = {
            enable = true;
            audio.enable = true;
            pulse.enable = true;

            alsa = {
              enable = true;
              support32Bit = pkgs.stdenv.hostPlatform.isx86;
            };

            extraConfig.pipewire."10-loopback" = {
              "context.modules" = [
                {
                  name = "libpipewire-module-loopback";
                  args = {
                    "node.description" = "playback loop";
                    "audio.position" = [
                      "FL"
                      "FR"
                    ];

                    "capture.props" = {
                      "node.name" = "playback_sink";
                      "node.description" = "playback-sink";
                      "media.class" = "Audio/Sink";
                    };

                    "playback.props" = {
                      "node.name" = "playback_sink.output";
                      "node.description" = "playback-sink-output";
                      "media.class" = "Audio/Source";
                      "node.passive" = true;
                    };
                  };
                }
              ];
            };
          };

          systemd.user.services = {
            pipewire.wantedBy = [ "default.target" ];
            pipewire-pulse.wantedBy = [ "default.target" ];
          };

          systemd.services.micmute-led-off = {
            description = "Turn off micmute LED at boot";
            wantedBy = [ "multi-user.target" ];
            after = [ "sysinit.target" ];

            serviceConfig = {
              Type = "oneshot";
              ExecStart = "${pkgs.bash}/bin/bash -c 'echo 0 > /sys/class/leds/platform::micmute/brightness || true'";
            };
          };
        }
        (lib.optionalAttrs (lib.hasAttrByPath [ "services" "pipewire" "extraLadspaPackages" ] options) {
          services.pipewire.extraLadspaPackages = [ pkgs.rnnoise-plugin ];
        })
      ];
    };
}
