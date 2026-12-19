{
  config,
  lib,
  nixosModules,
  ...
}: let
  # 7825 is used by services.goVanity.
  listenAddress = "127.0.0.1:7826";
  credentialsSecret = ../secrets/gsc-mcp-credentials.age;
  tokenSecret = ../secrets/gsc-mcp-token.age;
  hasCredentialsSecret = builtins.pathExists credentialsSecret;
  hasTokenSecret = builtins.pathExists tokenSecret;
  hasSecrets = hasCredentialsSecret && hasTokenSecret;
in {
  imports = [nixosModules.gsc-mcp];

  # The operator provisions these agenix secrets before gsc-mcp starts.
  age.secrets =
    lib.optionalAttrs hasCredentialsSecret {
      gsc-mcp-credentials.file = credentialsSecret;
    }
    // lib.optionalAttrs hasTokenSecret {
      gsc-mcp-token.file = tokenSecret;
    };

  services.gsc-mcp = {
    enable = true;
    inherit listenAddress;
    credentialsFile = config.age.secrets.gsc-mcp-credentials.path or "/run/agenix/gsc-mcp-credentials";
    tokenFile = config.age.secrets.gsc-mcp-token.path or "/run/agenix/gsc-mcp-token";
  };

  systemd.services.gsc-mcp = {
    restartTriggers =
      lib.optional hasCredentialsSecret config.age.secrets.gsc-mcp-credentials.file
      ++ lib.optional hasTokenSecret config.age.secrets.gsc-mcp-token.file;
    unitConfig.ConditionPathExists = lib.optionals (!hasSecrets) [
      "/run/agenix/gsc-mcp-credentials.age-not-provisioned"
    ];
  };

  # Expose the gsc-mcp CLI (including `gsc-mcp login`) on trip.
  environment.systemPackages = [
    config.services.gsc-mcp.package
  ];

  services.caddy.virtualHosts."trip.spotted-gar.ts.net".extraConfig = ''
    handle /gsc-mcp/mcp {
      log_skip
      header >Cache-Control "private, no-store"
      rate_limit {
        zone gsc_mcp {
          key {client_ip}
          events 60
          window 1m
          ipv6_prefix 64
        }
      }
      uri strip_prefix /gsc-mcp
      reverse_proxy ${listenAddress} {
        header_up X-Forwarded-For {client_ip}
      }
    }
    handle /gsc-mcp {
      respond 404
    }
    handle /gsc-mcp/* {
      respond 404
    }
  '';
}
