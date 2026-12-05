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
    spotify
    bruno
    bitwarden-desktop
    slack
    obsidian
    vscodium
    chromium
    teleport            # tsh + Teleport Connect

    # --- CLI de base ---
    htop
    ripgrep
    fd
    jq
    unzip
    tree
    nmap
    traceroute
    whois

    # --- Dev ---
    gh
    git-lfs
    gnumake
    cmake
    gcc
    go
    python3
    pipx
    podman-compose      # `podman compose` (docker-compose.yml)

    # --- Ops / géo ---
    kubectl
    opentofu

    # --- YubiKey ---
    yubikey-manager     # ykman (CLI)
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
      rebuild = "nh os switch";              # nh demande sudo lui-même
      update = "nh os switch --update";      # nix flake update + rebuild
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
  programs.btop.enable = true;      # moniteur système (module HM -> thème Stylix appliqué)

  # nix-index (base pré-calculée, rien à indexer soi-même) :
  #  - commande introuvable -> fish indique quel paquet la fournit
  #  - `, cowsay` lance un programme sans l'installer (comma)
  #  - `nix-locate bin/ffmpeg` : quel paquet contient ce fichier
  programs.nix-index.enable = true;
  programs.nix-index-database.comma.enable = true;

  # --- Terminal : Ghostty ----------------------------------------------------
  # Couleurs et police fournies par Stylix. Doc : https://ghostty.org/docs/config
  programs.ghostty = {
    enable = true;
    enableFishIntegration = true;
    settings = {
      window-padding-x = 8;
      window-padding-y = 8;
      copy-on-select = "clipboard";
    };
  };

  # Stylix côté utilisateur : même raison que dans configuration.nix.
  stylix.targets.qt.enable = false;

  # --- KDE Plasma : plasma-manager ------------------------------------------------
  # Doc : https://nix-community.github.io/plasma-manager/options.xhtml
  # overrideConfig : à chaque rebuild, les fichiers de config KDE (kdeglobals,
  # kwinrc, raccourcis, clavier, souris...) sont effacés puis réécrits avec
  # SEULEMENT ce qui est déclaré ici. Un réglage fait dans Paramètres système
  # est donc perdu au prochain rebuild : le reporter ici. Pour retrouver le nom
  # d'un réglage fait à la main : `nix run github:nix-community/plasma-manager`
  # (rc2nix) affiche la config actuelle en Nix.
  programs.plasma = {
    enable = true;
    overrideConfig = true;

    # Ghostty comme terminal par défaut (Dolphin "Ouvrir un terminal", etc.).
    configFile.kdeglobals.General = {
      TerminalApplication = "ghostty";
      TerminalService = "com.mitchellh.ghostty.desktop";
    };

    shortcuts = {
      "services/com.mitchellh.ghostty.desktop"._launch = "Ctrl+Alt+T";
      "services/org.kde.konsole.desktop"._launch = [ ];   # libère Ctrl+Alt+T
    };
  };

  # direnv + nix-direnv : charge un environnement de dev par projet (.envrc)
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  # Même logique que system.stateVersion : ne pas changer après la 1re install.
  home.stateVersion = "26.11";

  programs.home-manager.enable = true;
}
