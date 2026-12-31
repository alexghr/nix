{
  config,
  lib,
  pkgs,
  ...
}: let
  domain = "cache.alexghr.me";
  listenAddress = "127.0.0.1:8080";
  tunnelPort = 8081;
  secretFile = ../secrets/atticd.age;
  hasSecret = builtins.pathExists secretFile;
  envFile = config.age.secrets.atticd.path or "/run/agenix/atticd";

  proxy = ''
    # Prevent proxies/CDNs from caching authenticated API responses or private
    # cache reads while keeping public binary cache reads (e.g. /main/*.narinfo,
    # /main/nar/*) cacheable.
    @no_cache path /_api/* /*/attic-cache-info /private /private/*
    header @no_cache >Cache-Control "private, no-store"

    reverse_proxy ${listenAddress} {
      header_up X-Forwarded-For {client_ip}
    }
  '';
in {
  # The operator provisions this agenix environment file before atticd starts.
  age.secrets = lib.optionalAttrs hasSecret {
    atticd.file = secretFile;
  };

  services.atticd = {
    enable = true;
    mode = "monolithic";
    environmentFile = envFile;
    settings = {
      listen = listenAddress;
      allowed-hosts = [domain];
      api-endpoint = "https://${domain}/";
      require-proof-of-possession = true;
      database.url = "sqlite:///var/lib/atticd/server.db?mode=rwc";
      storage = {
        type = "local";
        path = "/var/lib/atticd/storage";
      };
      compression.type = "zstd";
      chunking = {
        nar-size-threshold = 64 * 1024;
        min-size = 16 * 1024;
        avg-size = 64 * 1024;
        max-size = 256 * 1024;
      };
      garbage-collection = {
        interval = "12 hours";
        default-retention-period = "60 days";
      };
    };
  };

  systemd.services.atticd = {
    restartTriggers = lib.optional hasSecret config.age.secrets.atticd.file;
    unitConfig.ConditionPathExists = lib.optionals (!hasSecret) [
      "/run/agenix/atticd.age-not-provisioned"
    ];
  };

  environment.systemPackages = [
    pkgs.attic-client
  ];

  services.caddy = {
    # Only the local cloudflared ingress on 127.0.0.1:8081 may supply Cloudflare's visitor IP.
    globalConfig = ''
      servers 127.0.0.1:${toString tunnelPort} {
        trusted_proxies static 127.0.0.1/32
        client_ip_headers CF-Connecting-IP
      }
    '';

    virtualHosts = {
      ${domain}.extraConfig =
        ''
          tls {
            dns cloudflare {env.CF_DNS_API_TOKEN}
            resolvers 1.1.1.1 1.0.0.1
          }
        ''
        + proxy;

      "http://${domain}:${toString tunnelPort}" = {
        listenAddresses = ["127.0.0.1"];
        extraConfig = proxy;
      };
    };
  };
}
