pkgs: with pkgs;
{
  script = ''
    set -euo pipefail

    printf -- "----------\n%s\n----------\n\n" "$(date)"

    run_as_hays() { /usr/bin/sudo -i -u hays -- "$@"; }

    echo "Disk usage before maintenance:"
    df -h /nix
    echo

    echo "Pruning system generations (keeping latest 7)..."
    nix-env --delete-generations +7 -p /nix/var/nix/profiles/system 2>&1
    echo

    echo "Pruning user profile generations (keeping latest 7)..."
    for profile in \
      /Users/hays/.local/state/nix/profiles/profile \
      /Users/hays/.local/state/nix/profiles/channels; do
      if [ -e "$profile" ]; then
        run_as_hays ${pkgs.nix}/bin/nix-env --delete-generations +7 -p "$profile" 2>&1
      fi
    done
    echo

    echo "Running nix-collect-garbage..."
    nix-collect-garbage 2>&1
    echo

    echo "Optimising Nix store..."
    nix store optimise 2>&1
    echo

    echo "Pruning stale Nix eval/tarball caches (>30 days)..."
    run_as_hays ${pkgs.findutils}/bin/find /Users/hays/.cache/nix -maxdepth 2 \
      -path '/Users/hays/.cache/nix/eval-cache-v*/*.sqlite*' \
      -type f -mtime +30 -delete 2>&1 || true
    if [ -d /Users/hays/.cache/nix/tarball-cache-v2 ]; then
      run_as_hays ${pkgs.git}/bin/git -C /Users/hays/.cache/nix/tarball-cache-v2 \
        gc --auto --prune=30.days.ago 2>&1 || true
    fi
    echo

    echo "Disk usage after maintenance:"
    df -h /nix
    printf "\nSUCCESS: nix cache maintenance completed\n"
  '';
  serviceConfig = {
    StartCalendarInterval = [{ Hour = 4; Minute = 0; }];
    RunAtLoad = false;
    ProcessType = "Background";
    LowPriorityIO = true;
    LowPriorityBackgroundIO = true;
    StandardOutPath = "/var/log/nix-cache-maintenance.log";
    StandardErrorPath = "/var/log/nix-cache-maintenance-error.log";
    UserName = "root";
  };
  path = [ pkgs.nix pkgs.git pkgs.coreutils pkgs.findutils ];
}
