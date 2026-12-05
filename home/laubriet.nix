# =============================================================================
# Configuration UTILISATEUR via home-manager (pas besoin de root).
# Doc des options : https://home-manager-options.extranix.com
# Appliquée en même temps que le système par nixos-rebuild.
# =============================================================================
{ config, pkgs, ... }:

{
  home.username = "laubriet";
  home.homeDirectory = "/home/laubriet";

  # Paquets de l'utilisateur. Chercher un nom : https://search.nixos.org/packages
  home.packages = with pkgs; [
    # --- Applications graphiques ---
    thunderbird
    spotify
    postman
    bitwarden-desktop
    slack
    obsidian
    flameshot
    vscodium
    chromium
    teleport            # tsh + Teleport Connect

    # --- CLI de base ---
    htop
    btop
    ripgrep
    fd
    jq
    unzip
    tree
    nmap
    traceroute
    whois
    iperf3

    # --- Dev ---
    gh
    git-lfs
    gnumake
    cmake
    gcc
    go
    python3
    pipx
    nodejs

    # --- Ops / géo ---
    kubectl
    opentofu
    gdal
    postgresql          # client psql
    yubikey-manager
  ];

  # --- Git -------------------------------------------------------------------
  programs.git = {
    enable = true;
    settings = {
      user.name = "Lucas Aubriet";
      # TODO: user.email = "...";  (laissé hors du repo public/privé volontairement)
      init.defaultBranch = "main";
      url."ssh://git@proj.mapgears.com/".insteadOf = "https://proj.mapgears.com/";
    };
  };

  # --- Shell : fish + starship -----------------------------------------------
  # fish : autosuggestions, coloration syntaxique, complétions sans plugin.
  programs.fish = {
    enable = true;
    interactiveShellInit = ''
      set -g fish_greeting   # pas de message d'accueil
    '';
    shellAbbrs = {
      # Abréviations : se déploient quand on tape espace (visible dans l'historique).
      g = "git";
      gs = "git status";
      k = "kubectl";
      rebuild = "sudo nixos-rebuild switch --flake ~/Repos/nix-config#latitude";
      update = "nix flake update --flake ~/Repos/nix-config";
    };
    shellAliases = {
      ls = "eza --icons";
      ll = "eza -l --icons --git";
      la = "eza -la --icons --git";
      cat = "bat --paging=never";
    };
  };

  programs.starship.enable = true;  # prompt (dossier, branche git, langage...)
  programs.eza.enable = true;       # ls moderne
  programs.bat.enable = true;       # cat avec coloration
  programs.fzf.enable = true;       # Ctrl-R historique, Ctrl-T fichiers
  programs.zoxide.enable = true;    # `z projet` pour sauter dans un dossier

  # direnv + nix-direnv : charge un environnement de dev par projet (.envrc)
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  # Même logique que system.stateVersion : ne pas changer après la 1re install.
  home.stateVersion = "26.11";

  programs.home-manager.enable = true;
}
