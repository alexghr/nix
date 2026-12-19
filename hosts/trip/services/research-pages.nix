{
  config,
  lib,
  pkgs,
  ...
}: let
  repoDir = "${config.services.forgejo.repositoryRoot}/codex/research.git";
  branch = "main";
  stateDir = "/var/lib/research-pages";

  syncScript = pkgs.writeShellApplication {
    name = "research-pages-sync";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.git
      pkgs.gnutar
    ];
    text = ''
      export GIT_CONFIG_NOSYSTEM=1
      export GIT_CONFIG_GLOBAL=/dev/null

      repo=${lib.escapeShellArg repoDir}
      state_dir=${lib.escapeShellArg stateDir}
      releases_dir="$state_dir/releases"
      current_link="$state_dir/current"

      rev="$(git -c safe.directory="$repo" -C "$repo" rev-parse --verify "refs/heads/${branch}")"
      target="$releases_dir/$rev"

      if [ -d "$target" ] && [ "$(readlink "$current_link" 2>/dev/null || true)" = "releases/$rev" ]; then
        exit 0
      fi

      mkdir -p "$releases_dir"

      staging=""
      tmp_link=""
      cleanup() {
        if [ -n "$staging" ]; then
          rm -rf "$staging"
        fi
        if [ -n "$tmp_link" ]; then
          rm -f "$tmp_link"
        fi
      }
      trap cleanup EXIT

      if [ ! -d "$target" ]; then
        staging="$(mktemp -d "$releases_dir/.staging.XXXXXX")"
        chmod 0755 "$staging"
        git -c safe.directory="$repo" -C "$repo" archive --format=tar "$rev" \
          | tar --no-same-owner --no-same-permissions -x -C "$staging"
        mv "$staging" "$target"
        staging=""
      fi

      tmp_link="$state_dir/.current.tmp.$$"
      ln -sfn "releases/$rev" "$tmp_link"
      mv -Tf "$tmp_link" "$current_link"
      tmp_link=""

      shopt -s nullglob dotglob
      for entry in "$releases_dir"/*; do
        if [ "$entry" != "$target" ]; then
          rm -rf "$entry"
        fi
      done
    '';
  };
in {
  systemd.services.research-pages-sync = {
    description = "Sync codex/research static pages from Forgejo";
    after = ["local-fs.target" "forgejo.service"];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${syncScript}/bin/research-pages-sync";
      User = config.services.forgejo.user;
      Group = config.services.forgejo.group;
      StateDirectory = "research-pages";
      StateDirectoryMode = "0755";
      UMask = "0022";
      NoNewPrivileges = true;
      PrivateDevices = true;
      PrivateNetwork = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      RestrictAddressFamilies = ["none"];
    };
  };

  systemd.timers.research-pages-sync = {
    description = "Periodically sync codex/research static pages";
    wantedBy = ["timers.target"];
    timerConfig = {
      OnActiveSec = "5s";
      OnCalendar = "*:0/2";
      AccuracySec = "15s";
      Unit = "research-pages-sync.service";
    };
  };

  services.caddy.virtualHosts."trip.spotted-gar.ts.net".extraConfig = ''
    redir /research /research/ 302
    handle_path /research/* {
      root * ${stateDir}/current
      file_server browse
    }
  '';
}
