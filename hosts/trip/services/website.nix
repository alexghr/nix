{config, ...}: let
  mcpListenAddress = "127.0.0.1:6572";
in {
  age.secrets.website_env.file = ../secrets/website_env.age;
  services.alexghr-me = {
    enable = true;
    environmentFile = config.age.secrets.website_env.path;
    environment = {
      PUBLIC_URL = "https://www.alexghr.me";
      MCP_LISTEN_ADDR = mcpListenAddress;
    };
  };

  systemd.services.alexghr-me = {
    restartTriggers = [config.age.secrets.website_env.file];
  };

  environment.systemPackages = [
    config.services.alexghr-me.package # add mkpost
  ];

  services.caddy.virtualHosts."trip.spotted-gar.ts.net".extraConfig = ''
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
}
