{
  config,
  lib,
  ...
}: let
  domain = "ntfy.alexghr.me";
  listenAddress = "127.0.0.1:2586";
  mcpPort = "8780";
  mcpSecret = ../secrets/ntfy-mcp.age;
  hasMcpSecret = builtins.pathExists mcpSecret;
in {
  services.ntfy-sh = {
    enable = true;
    settings = {
      base-url = "https://${domain}";
      listen-http = listenAddress;
      behind-proxy = true;
      auth-default-access = "deny-all";
      upstream-base-url = "https://ntfy.sh";
    };
  };

  services.caddy.virtualHosts.${domain}.extraConfig = ''
    tls {
      dns cloudflare {env.CF_DNS_API_TOKEN}
      resolvers 1.1.1.1 1.0.0.1
    }
    reverse_proxy ${listenAddress}
  '';

  # The operator provisions this agenix environment file before enabling MCP.
  age.secrets = lib.optionalAttrs hasMcpSecret {
    ntfy-mcp.file = mcpSecret;
  };

  virtualisation.oci-containers.containers.ntfy-mcp = {
    autoStart = hasMcpSecret;
    image = "ghcr.io/cyanheads/ntfy-mcp-server@sha256:5e624b89a29cbbd2c9108d7369a7a016a792e95ee4ce8942b7ce4a5dbba0a728"; # v2.4.3
    environment = {
      MCP_TRANSPORT_TYPE = "http";
      MCP_HTTP_HOST = "127.0.0.1";
      MCP_HTTP_PORT = mcpPort;
      MCP_AUTH_MODE = "jwt";
      MCP_JWT_EXPECTED_ISSUER = "trip";
      MCP_JWT_EXPECTED_AUDIENCE = "ntfy-mcp";
      NTFY_BASE_URL = "http://${listenAddress}";
      NTFY_BLOCK_PRIVATE_HOSTS = "true";
    };
    environmentFiles = lib.optional hasMcpSecret config.age.secrets.ntfy-mcp.path;
    extraOptions = ["--network=host" "--cap-drop=ALL" "--security-opt=no-new-privileges"];
  };

  systemd.services.docker-ntfy-mcp = {
    after = ["ntfy-sh.service"];
    requires = ["ntfy-sh.service"];
    unitConfig.ConditionPathExists = config.age.secrets.ntfy-mcp.path or "/run/agenix/ntfy-mcp.age-not-provisioned";
  };
}
