{
  config,
  lib,
  pkgs,
  ...
}: let
  passwordSecret = ../secrets/restic-password.age;
  rcloneSecret = ../secrets/restic-rclone.age;
  hasPasswordSecret = builtins.pathExists passwordSecret;
  hasRcloneSecret = builtins.pathExists rcloneSecret;
  hasSecrets = hasPasswordSecret && hasRcloneSecret;

  stagingDir = "/var/backups/sqlite";

  sqliteDatabases = [
    {
      name = "alexghr-me";
      src = "${config.systemd.services.alexghr-me.environment.STATE_DIR}/db.sqlite3";
      dst = "${stagingDir}/alexghr-me/db.sqlite3";
    }
    {
      name = "forgejo";
      src = config.services.forgejo.database.path;
      dst = "${stagingDir}/forgejo/forgejo.db";
    }
    {
      name = "grafana";
      src = config.services.grafana.settings.database.path;
      dst = "${stagingDir}/grafana/grafana.db";
    }
    {
      name = "ntfy-sh";
      src = config.services.ntfy-sh.settings.auth-file;
      dst = "${stagingDir}/ntfy-sh/user.db";
    }
  ];

  backupSqliteCommands =
    lib.concatMapStringsSep "\n" (db: ''
      backup_sqlite ${lib.escapeShellArg db.src} ${lib.escapeShellArg db.dst}
    '')
    sqliteDatabases;
in {
  # The operator provisions these agenix secrets before backups run.
  age.secrets =
    lib.optionalAttrs hasPasswordSecret {
      restic-password.file = passwordSecret;
    }
    // lib.optionalAttrs hasRcloneSecret {
      # rclone updates this file in tmpfs when refreshing Google Drive OAuth2 tokens.
      restic-rclone = {
        file = rcloneSecret;
        mode = "0600";
      };
    };

  services.restic.backups.gdrive = {
    initialize = true;
    repository = "rclone:gdrive:backups/trip";
    passwordFile = config.age.secrets.restic-password.path or "/run/agenix/restic-password";
    rcloneConfigFile = config.age.secrets.restic-rclone.path or "/run/agenix/restic-rclone";
    rcloneOptions = {
      # Permanently delete pruned objects instead of filling Google Drive Trash.
      drive-use-trash = false;
    };

    # Intentionally excluded from backups:
    # - /var/lib/atticd (reproducible Nix binary cache; storage/ is multi-GB
    #   rebuildable data and server.db is coupled to storage/ chunk refs —
    #   recreate `main` and `private` caches and update atticPublicKey /
    #   atticPrivatePublicKey in modules/nix.nix on DR)
    # - /var/lib/research-pages (derived from Forgejo's codex/research.git)
    # - gsc-mcp, github-traffic-mcp, ntfy-mcp, forgejo-mcp, blocky, caddy,
    #   cloudflared, go-vanity, homepage-dashboard (stateless or config/secrets
    #   tracked in git)
    # - prometheus2, loki, tempo, otel (ephemeral observability telemetry)
    # - /var/lib/libvirt/images/homeassistant/haos.qcow2 (live multi-GB VM disk)
    paths = [
      stagingDir
      config.services.forgejo.stateDir
      config.services.webdav.settings.directory
    ];

    exclude = [
      # Forgejo's live SQLite DB is dumped consistently into stagingDir.
      config.services.forgejo.database.path
      "${config.services.forgejo.database.path}-wal"
      "${config.services.forgejo.database.path}-shm"
      "${config.services.forgejo.database.path}-journal"
      # Reproducible/ephemeral Forgejo runtime state and caches.
      "${config.services.forgejo.stateDir}/data/indexers"
      "${config.services.forgejo.stateDir}/data/queues"
      "${config.services.forgejo.stateDir}/data/repo-archive"
      "${config.services.forgejo.stateDir}/data/sessions"
      "${config.services.forgejo.stateDir}/data/tmp"
      "${config.services.forgejo.stateDir}/log"
    ];

    extraBackupArgs = [
      "--exclude-caches"
    ];

    backupPrepareCommand = ''
      #!${pkgs.runtimeShell}
      set -euo pipefail
      umask 077

      ${pkgs.coreutils}/bin/rm -rf ${lib.escapeShellArg stagingDir}
      ${pkgs.coreutils}/bin/install -d -m 0700 ${lib.escapeShellArg stagingDir}

      backup_sqlite() {
        local src="$1"
        local dst="$2"

        if [ ! -f "$src" ]; then
          echo "Expected SQLite database not found: $src" >&2
          return 1
        fi

        ${pkgs.coreutils}/bin/install -d -m 0700 "$(${pkgs.coreutils}/bin/dirname "$dst")"
        ${pkgs.sqlite}/bin/sqlite3 -cmd ".timeout 10000" "$src" ".backup '$dst'"

        # Avoid leaving root-owned WAL/SHM sidecar files on non-root service databases.
        local src_uid
        src_uid="$(${pkgs.coreutils}/bin/stat -c '%u' "$src")"
        if [ "$src_uid" != "0" ]; then
          for sidecar in "$src-wal" "$src-shm"; do
            if [ -e "$sidecar" ] && [ "$(${pkgs.coreutils}/bin/stat -c '%u' "$sidecar")" = "0" ]; then
              ${pkgs.coreutils}/bin/chown --reference="$src" "$sidecar"
            fi
          done
        fi
      }

      ${backupSqliteCommands}
    '';

    backupCleanupCommand = ''
      #!${pkgs.runtimeShell}
      set -euo pipefail
      ${pkgs.coreutils}/bin/rm -rf ${lib.escapeShellArg stagingDir}
    '';

    timerConfig = {
      OnCalendar = "03:00";
      RandomizedDelaySec = "30m";
      Persistent = true;
    };

    pruneOpts = [
      "--keep-daily 7"
      "--keep-weekly 4"
      "--keep-monthly 6"
      "--keep-yearly 1"
    ];

    checkOpts = [
      "--with-cache"
    ];
  };

  systemd.services.restic-backups-gdrive = {
    unitConfig.ConditionPathExists = lib.optionals (!hasSecrets) [
      "/run/agenix/restic-password.age-not-provisioned"
    ];
  };

  environment.systemPackages = [
    pkgs.rclone
  ];
}
