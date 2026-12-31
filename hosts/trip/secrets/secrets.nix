let
  alexghrKeys = (import ../../../alexghr.keys.nix).ssh;
  hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKyf9c+3WI1bIG0w1o83UCSE4lbhpUEqahjZUPTJKgoL";
in {
  "tailscale.age".publicKeys = alexghrKeys ++ [hostKey];
  "uptimerobot.age".publicKeys = alexghrKeys ++ [hostKey];
  "caddy.age".publicKeys = alexghrKeys ++ [hostKey];
  "webdav_env.age".publicKeys = alexghrKeys ++ [hostKey];
  "cloudflare-tunnel.age".publicKeys = alexghrKeys ++ [hostKey];
  "ntfy-mcp.age".publicKeys = alexghrKeys ++ [hostKey];
  "website_env.age".publicKeys = alexghrKeys ++ [hostKey];
  "gsc-mcp-credentials.age".publicKeys = alexghrKeys ++ [hostKey];
  "gsc-mcp-token.age".publicKeys = alexghrKeys ++ [hostKey];
  "github-traffic-mcp-pat.age".publicKeys = alexghrKeys ++ [hostKey];
  "github-traffic-mcp-token.age".publicKeys = alexghrKeys ++ [hostKey];
  "atticd.age".publicKeys = alexghrKeys ++ [hostKey];
  "restic-password.age".publicKeys = alexghrKeys ++ [hostKey];
  "restic-rclone.age".publicKeys = alexghrKeys ++ [hostKey];
}
