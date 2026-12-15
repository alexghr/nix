{
  config,
  pkgs,
  ...
}: {
  # let caddy reuse certificates from tailscale
  services.tailscale.permitCertUid = builtins.toString config.users.users.caddy.uid;
  networking.firewall.allowedTCPPorts = [80 443];

  age.secrets.caddy.file = ../secrets/caddy.age;

  systemd.services.caddy = {
    serviceConfig = {
      EnvironmentFile = config.age.secrets.caddy.path;
    };
  };

  services.caddy = {
    enable = true;
    package = pkgs.caddy.withPlugins {
      plugins = [
        "github.com/caddy-dns/cloudflare@v0.2.4"
        "github.com/mholt/caddy-ratelimit@v0.1.1-0.20260612195517-5625512f24f6"
      ];
      hash = "sha256-7d7oUxabEfLQJBeuGgzJJZOuPSn+cahNiaBlnXlJwsE=";
    };
    email = "{env.ADMIN_EMAIL}";

    virtualHosts = {
      "trip.spotted-gar.ts.net".extraConfig = ''
        tls {
          get_certificate tailscale
        }
      '';
    };
  };
}
