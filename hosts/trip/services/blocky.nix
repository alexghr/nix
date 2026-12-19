{...}: let
  apiPort = 4000;
in {
  networking.firewall = {
    allowedTCPPorts = [53 apiPort];
    allowedUDPPorts = [53];
  };

  services.prometheus.scrapeConfigs = [
    {
      job_name = "blocky.trip";
      static_configs = [
        {
          targets = ["127.0.0.1:${toString apiPort}"];
        }
      ];
    }
  ];

  services.blocky = {
    enable = true;
    settings = {
      upstreams = {
        groups.default = [
          "1.1.1.1"
          "8.8.8.8"
          "9.9.9.9"
        ];
      };
      blocking = {
        blackLists.ads = [
          "https://s3.amazonaws.com/lists.disconnect.me/simple_ad.txt"
        ];
        clientGroupsBlock.default = ["ads"];
      };

      caching = {
        # respect TTL
        minTime = "0m";
        maxTime = "0m";
        prefetching = true;

        # cache NXDOMAIN responses for 5 minutes
        cacheTimeNegative = "5m";
      };

      ports.http = "0.0.0.0:${toString apiPort}";
      prometheus.enable = true;
      customDNS = {
        # Suppress upstream fallback for unmapped record types (e.g. AAAA/HTTPS)
        # on custom-mapped names so dual-stack LAN clients stay on 192.168.1.48
        # instead of following Cloudflare's public IPv6 records for cache.alexghr.me.
        filterUnmappedTypes = true;
        rewrite = {
          "home" = "localdomain";
        };
        mapping = {
          "cache.alexghr.me" = "192.168.1.48";
          "forge.alexghr.me" = "192.168.1.48";
          "homeassistant.localdomain" = "192.168.1.54";
          "palpatine.localdomain" = "192.168.1.42";
          "trip.localdomain" = "192.168.1.48";
          "unifi.localdomain" = "192.168.1.1";
          "pizero.localdomain" = "192.168.1.75";
        };
      };
    };
  };
}
