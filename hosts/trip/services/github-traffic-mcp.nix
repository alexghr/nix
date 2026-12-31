{
  config,
  lib,
  nixosModules,
  ...
}: let
  listenAddress = "127.0.0.1:7827";
  githubTokenSecret = ../secrets/github-traffic-mcp-pat.age;
  tokenSecret = ../secrets/github-traffic-mcp-token.age;
  hasGithubTokenSecret = builtins.pathExists githubTokenSecret;
  hasTokenSecret = builtins.pathExists tokenSecret;
  hasSecrets = hasGithubTokenSecret && hasTokenSecret;
in {
  imports = [nixosModules.github-traffic-mcp];

  # The operator provisions these agenix secrets before github-traffic-mcp starts.
  age.secrets =
    lib.optionalAttrs hasGithubTokenSecret {
      github-traffic-mcp-pat.file = githubTokenSecret;
    }
    // lib.optionalAttrs hasTokenSecret {
      github-traffic-mcp-token.file = tokenSecret;
    };

  services.github-traffic-mcp = {
    enable = true;
    inherit listenAddress;
    githubTokenFile = config.age.secrets.github-traffic-mcp-pat.path or "/run/agenix/github-traffic-mcp-pat";
    tokenFile = config.age.secrets.github-traffic-mcp-token.path or "/run/agenix/github-traffic-mcp-token";
  };

  systemd.services.github-traffic-mcp = {
    restartTriggers =
      lib.optional hasGithubTokenSecret config.age.secrets.github-traffic-mcp-pat.file
      ++ lib.optional hasTokenSecret config.age.secrets.github-traffic-mcp-token.file;
    unitConfig.ConditionPathExists = lib.optionals (!hasSecrets) [
      "/run/agenix/github-traffic-mcp-pat.age-not-provisioned"
    ];
  };

  environment.systemPackages = [
    config.services.github-traffic-mcp.package
  ];

  services.caddy.virtualHosts."trip.spotted-gar.ts.net".extraConfig = ''
    handle /github-traffic-mcp/mcp {
      log_skip
      header >Cache-Control "private, no-store"
      rate_limit {
        zone github_traffic_mcp {
          key {client_ip}
          events 60
          window 1m
          ipv6_prefix 64
        }
      }
      uri strip_prefix /github-traffic-mcp
      reverse_proxy ${listenAddress} {
        header_up X-Forwarded-For {client_ip}
      }
    }
    handle /github-traffic-mcp {
      respond 404
    }
    handle /github-traffic-mcp/* {
      respond 404
    }
  '';
}
