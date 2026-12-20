{
  config,
  lib,
  pkgs,
  ...
}: let
  passwordSecret = ./secrets/restic-password.age;
  rcloneSecret = ./secrets/restic-rclone.age;
  hasPasswordSecret = builtins.pathExists passwordSecret;
  hasRcloneSecret = builtins.pathExists rcloneSecret;
  hasSecrets = hasPasswordSecret && hasRcloneSecret;

  homeDir = config.users.users.ag.home;
  stagingDir = "/var/backups/sqlite";

  # Optional SQLite databases dumped consistently before backup when present.
  sqliteDatabases = [
    {
      name = "pact";
      src = "${homeDir}/.local/state/pact/store.sqlite";
      dst = "${stagingDir}/pact/store.sqlite";
    }
  ];

  backupSqliteCommands =
    lib.concatMapStringsSep "\n" (db: ''
      backup_sqlite_if_exists ${lib.escapeShellArg db.src} ${lib.escapeShellArg db.dst}
    '')
    sqliteDatabases;

  resticTrip = pkgs.writeShellApplication {
    name = "restic-trip";
    runtimeInputs = [pkgs.openssh];
    text = ''
      cmd="restic-gdrive"
      for arg in "$@"; do
        cmd+=" $(printf '%q' "$arg")"
      done
      exec ssh trip "$cmd"
    '';
  };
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
    # Distinct top-level folder so palpatine's drive.file OAuth client does not
    # create a duplicate `backups` folder alongside trip's client in Google Drive.
    repository = "rclone:gdrive:restic-palpatine";
    passwordFile = config.age.secrets.restic-password.path or "/run/agenix/restic-password";
    rcloneConfigFile = config.age.secrets.restic-rclone.path or "/run/agenix/restic-rclone";
    rcloneOptions = {
      # Permanently delete pruned objects instead of filling Google Drive Trash.
      drive-use-trash = false;
    };
    inhibitsSleep = true;

    # Whole-home backup + exclusions catches loose personal files in ~ while
    # keeping Drive usage small. Intentionally excluded outside ~:
    # - /etc/ssh (host keys can be regenerated and agenix secrets re-encrypted via alexghrKeys)
    # - /var/lib/forgejo-runner-vm (reproducible CI VM disk ci.qcow2)
    # - /var/lib/docker, /var/lib/aztec (reproducible/stale system state)
    paths = [
      stagingDir
      homeDir
    ];

    exclude = [
      # Live SQLite DBs dumped consistently into stagingDir.
      "${homeDir}/.local/state/pact/store.sqlite"
      "${homeDir}/.local/state/pact/store.sqlite-wal"
      "${homeDir}/.local/state/pact/store.sqlite-shm"
      "${homeDir}/.local/state/pact/store.sqlite-journal"

      # Games, Wine, and non-save game runtime data.
      "${homeDir}/.local/share/Steam"
      "${homeDir}/.steam"
      "${homeDir}/Games"
      "${homeDir}/.local/share/lutris"
      "${homeDir}/.paradoxlauncher"
      "${homeDir}/.wine"
      "${homeDir}/.local/share/Paradox Interactive/Victoria 3/shadercache"
      "${homeDir}/.local/share/Paradox Interactive/Victoria 3/logs"
      "${homeDir}/.local/share/Paradox Interactive/Victoria 3/crashes"
      "${homeDir}/.local/share/Paradox Interactive/Victoria 3/dumps"

      # Caches & Trash.
      "${homeDir}/.cache"
      "${homeDir}/.local/share/Trash"
      "${homeDir}/.nv"
      "${homeDir}/.compose-cache"

      # Workspaces & reproducible toolchains.
      "${homeDir}/.local/state/pact/workspaces"
      "${homeDir}/.npm"
      "${homeDir}/.rustup"
      "${homeDir}/.yarn"
      "${homeDir}/.bb-crs"
      "${homeDir}/.foundry"
      "${homeDir}/.vscode"
      "${homeDir}/.local/share/nvim"
      "${homeDir}/go"
      "${homeDir}/.cargo"
      "${homeDir}/.bun"

      # Browsers & cloud-synced Electron apps.
      "${homeDir}/.config/google-chrome"
      "${homeDir}/.mozilla"
      "${homeDir}/.config/BraveSoftware"
      "${homeDir}/.config/Slack"
      "${homeDir}/.config/Code"
      "${homeDir}/.config/chromium"
      "${homeDir}/.config/Bitwarden"
      "${homeDir}/.local/share/TelegramDesktop"

      # AI agent caches/packages/tmp and CLI logs.
      "${homeDir}/.config/gcloud/logs"
      "${homeDir}/.codex/packages"
      "${homeDir}/.codex/cache"
      "${homeDir}/.codex/tmp"
      "${homeDir}/.codex/logs_*.sqlite*"
      "${homeDir}/.gemini/tmp"
      "${homeDir}/.claude/cache"

      # Large reproducible disk images and installers in Downloads.
      "${homeDir}/Downloads/*.iso"
      "${homeDir}/Downloads/*.img"
      "${homeDir}/Downloads/*.img.xz"
      "${homeDir}/Downloads/*.img.gz"
      "${homeDir}/Downloads/*.qcow2"
      "${homeDir}/Downloads/*.qcow2.xz"
      "${homeDir}/Downloads/*.AppImage"
      "${homeDir}/Downloads/ER-e50*.tar"

      # Code build artifacts & dependency trees (avoid `build*` so build.zig/build.rs/build.sh stay included).
      "${homeDir}/code/**/node_modules"
      "${homeDir}/code/**/target"
      "${homeDir}/code/**/dist"
      "${homeDir}/code/**/build"
      "${homeDir}/code/**/out"
      "${homeDir}/code/**/.devenv"
      "${homeDir}/code/**/.direnv"
      "${homeDir}/code/**/result"
      "${homeDir}/code/**/result-*"
      "${homeDir}/code/**/.venv"
      "${homeDir}/code/**/__pycache__"
      "${homeDir}/code/**/.pytest_cache"
      "${homeDir}/code/**/.mypy_cache"
      "${homeDir}/code/**/.ruff_cache"
      "${homeDir}/code/**/.next"
      "${homeDir}/code/**/.turbo"
    ];

    extraBackupArgs = [
      "--exclude-caches"
      "--exclude-if-present=.nobackup"
    ];

    backupPrepareCommand = ''
      #!${pkgs.runtimeShell}
      set -euo pipefail
      umask 077

      ${pkgs.coreutils}/bin/rm -rf ${lib.escapeShellArg stagingDir}
      ${pkgs.coreutils}/bin/install -d -m 0700 ${lib.escapeShellArg stagingDir}

      backup_sqlite_if_exists() {
        local src="$1"
        local dst="$2"

        if [ ! -f "$src" ]; then
          return 0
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

  systemd.services.restic-backups-gdrive = lib.mkIf (config.services.restic.backups ? gdrive) {
    unitConfig.ConditionPathExists = lib.optionals (!hasSecrets) [
      "/run/agenix/restic-password.age-not-provisioned"
    ];
  };

  environment.systemPackages = [
    pkgs.rclone
    resticTrip
  ];
}
