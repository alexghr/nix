{
  config,
  pkgs,
  ...
}: let
  domain = "ntfy.alexghr.me";
  listenAddress = "127.0.0.1:2586";
  tunnelPort = 8781;
  mcpHost = "127.0.0.1";
  mcpPort = "8780";
  mcpPath = "/ntfy-mcp/mcp";
  mcpEnv = config.age.secrets.ntfy-mcp.path;
  issuer = "trip";
  audience = "ntfy-mcp";

  proxy = zoneName: ''
    # ntfy clients can send credentials in the query string.
    log_skip
    header >Cache-Control "private, no-store"

    handle ${mcpPath} {
      rate_limit {
        zone ${zoneName} {
          key {client_ip}
          events 30
          window 1m
          ipv6_prefix 64
        }
      }
      reverse_proxy ${mcpHost}:${mcpPort} {
        header_up X-Forwarded-For {client_ip}
      }
    }
    handle /ntfy-mcp/* {
      respond 404
    }
    handle {
      reverse_proxy ${listenAddress} {
        header_up X-Forwarded-For {client_ip}
      }
    }
  '';
in {
  services.ntfy-sh = {
    enable = true;
    settings = {
      base-url = "https://${domain}";
      listen-http = listenAddress;
      behind-proxy = true;
      auth-default-access = "deny-all";
      enable-signup = false;
      enable-login = true;
      require-login = true;
      # Attachment download URLs are not protected by topic ACLs.
      attachment-cache-dir = "";
      upstream-base-url = "https://ntfy.sh";
    };
  };

  services.caddy = {
    # Only the local cloudflared ingress on 127.0.0.1:8781 may supply Cloudflare's visitor IP.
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
        + proxy "ntfy_mcp_direct";

      "http://${domain}:${toString tunnelPort}" = {
        listenAddresses = ["127.0.0.1"];
        extraConfig = proxy "ntfy_mcp_cloudflare";
      };
    };
  };

  age.secrets.ntfy-mcp.file = ../secrets/ntfy-mcp.age;

  virtualisation.oci-containers.containers.ntfy-mcp = {
    autoStart = true;
    image = "ghcr.io/cyanheads/ntfy-mcp-server@sha256:5e624b89a29cbbd2c9108d7369a7a016a792e95ee4ce8942b7ce4a5dbba0a728"; # v2.4.3
    environment = {
      MCP_TRANSPORT_TYPE = "http";
      MCP_HTTP_HOST = mcpHost;
      MCP_HTTP_PORT = mcpPort;
      MCP_HTTP_MAX_PORT_RETRIES = "0";
      MCP_HTTP_ENDPOINT_PATH = mcpPath;
      MCP_PUBLIC_URL = "https://${domain}";
      MCP_AUTH_MODE = "jwt";
      MCP_JWT_EXPECTED_ISSUER = issuer;
      MCP_JWT_EXPECTED_AUDIENCE = audience;
      NTFY_BASE_URL = "http://${listenAddress}";
      NTFY_BLOCK_PRIVATE_HOSTS = "true";
    };
    environmentFiles = [mcpEnv];
    extraOptions = ["--network=host" "--cap-drop=ALL" "--security-opt=no-new-privileges"];
  };

  systemd.services.docker-ntfy-mcp = {
    after = ["ntfy-sh.service"];
    requires = ["ntfy-sh.service"];
    restartTriggers = [config.age.secrets.ntfy-mcp.file];
    serviceConfig.ExecStartPre = [
      "${pkgs.gnugrep}/bin/grep -Eq ^MCP_AUTH_SECRET_KEY=[0-9a-f]{64}$ ${mcpEnv}"
      "${pkgs.gnugrep}/bin/grep -Eq ^NTFY_AUTH_TOKEN=tk_[-_A-Za-z0-9]{29}$ ${mcpEnv}"
    ];
  };

  environment.systemPackages = [
    (pkgs.writeScriptBin "ntfy-mcp-token" ''
      #!${pkgs.python3}/bin/python3 -I
      import base64, hmac, json, re, sys, time
      from pathlib import Path

      if len(sys.argv) != 2 or not re.fullmatch(r"[a-zA-Z0-9_-]{1,64}", sys.argv[1]):
          sys.exit("Usage: sudo ntfy-mcp-token CLIENT_ID")
      key, = re.findall(rb"^MCP_AUTH_SECRET_KEY=([0-9a-f]{64})$", Path("${mcpEnv}").read_bytes(), re.M)

      def encode(data):
          return base64.urlsafe_b64encode(data).rstrip(b"=")

      now = int(time.time())
      claims = {
          "iss": "${issuer}", "aud": "${audience}", "iat": now, "exp": now + 365 * 86400,
          "client_id": sys.argv[1], "sub": sys.argv[1], "tid": sys.argv[1], "scope": "ntfy",
      }
      body = encode(b'{"alg":"HS256","typ":"JWT"}') + b"." + encode(json.dumps(claims).encode())
      print((body + b"." + encode(hmac.digest(key, body, "sha256"))).decode())
    '')
  ];
}
