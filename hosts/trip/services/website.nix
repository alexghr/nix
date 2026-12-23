{config, ...}: let
  apexDomain = "alexghr.me";
  canonicalUrl = "https://www.alexghr.me";
  mcpListenAddress = "127.0.0.1:6572";
  apexRedirectPort = 6573;
in {
  age.secrets.website_env.file = ../secrets/website_env.age;
  services.alexghr-me = {
    enable = true;
    environmentFile = config.age.secrets.website_env.path;
    environment = {
      PUBLIC_URL = canonicalUrl;
      MCP_LISTEN_ADDR = mcpListenAddress;
    };
  };

  systemd.services.alexghr-me = {
    restartTriggers = [config.age.secrets.website_env.file];
  };

  environment.systemPackages = [
    config.services.alexghr-me.package # add mkpost
  ];

  services.caddy.virtualHosts = {
    "http://${apexDomain}:${toString apexRedirectPort}" = {
      listenAddresses = ["127.0.0.1"];
      extraConfig = ''
        header Cache-Control "public, max-age=86400"
        redir ${canonicalUrl}{uri} 308
      '';
    };

    "trip.spotted-gar.ts.net".extraConfig = ''
      handle /website-mcp/mcp {
        log_skip
        header >Cache-Control "private, no-store"
        rate_limit {
          zone website_mcp {
            key {client_ip}
            events 60
            window 1m
            ipv6_prefix 64
          }
        }
        uri strip_prefix /website-mcp
        reverse_proxy ${mcpListenAddress} {
          header_up Host {upstream_hostport}
          header_up X-Forwarded-For {client_ip}
        }
      }
      handle /website-mcp {
        respond 404
      }
      handle /website-mcp/* {
        respond 404
      }
    '';
  };
}
