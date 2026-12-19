{config, ...}: let
  tunnelId = "f08f4e17-3129-4b73-92b4-09d512b1b24c";
in {
  age.secrets.cloudflare-tunnel.file = ../secrets/cloudflare-tunnel.age;

  services.cloudflared = {
    enable = true;
    tunnels.${tunnelId} = {
      credentialsFile = config.age.secrets.cloudflare-tunnel.path;
      ingress."alexghr.me" = "http://${config.services.alexghr-me.listenAddress}";
      ingress."www.alexghr.me" = "http://${config.services.alexghr-me.listenAddress}";
      ingress.${config.services.goVanity.domain} = "http://127.0.0.1:${toString config.services.goVanity.port}";
      ingress."ntfy.alexghr.me" = "http://127.0.0.1:8781";
      ingress."cache.alexghr.me" = "http://127.0.0.1:8081";
      default = "http_status:404";
    };
  };

  systemd.services."cloudflared-tunnel-${tunnelId}" = {
    wants = ["alexghr-me.service" "caddy.service"];
    after = ["alexghr-me.service" "caddy.service"];
  };
}
