# =============================================================================
# Configuration UTILISATEUR via home-manager (pas besoin de root).
# Doc des options : https://home-manager-options.extranix.com
# Appliquée en même temps que le système par nixos-rebuild.
# =============================================================================
{ config, pkgs, lib, ... }:

{
  imports = [ ./mapgears.nix ];   # outils de travail Mapgears (Kubernetes, Teleport, devenv...)

  home.username = "laubriet";
  home.homeDirectory = "/home/laubriet";

  # Paquets de l'utilisateur. Chercher un nom : https://search.nixos.org/packages
  home.packages = with pkgs; [
    # --- Applications graphiques ---
    spotify
    obsidian
    vscodium
    chromium

    # --- Bureau GNOME (installation minimale, voir configuration.nix) ---
    nautilus            # Fichiers
    loupe               # images
    papers              # PDF
    gnome-text-editor
    gnome-calculator
    file-roller         # archives (zip, tar...)
    baobab              # analyse de l'espace disque
    gnomeExtensions.appindicator  # icônes de la barre système (Slack, etc.)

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
      # Désactivé pour le moment (proj.mapgears.com) :
      # url."ssh://git@proj.mapgears.com/".insteadOf = "https://proj.mapgears.com/";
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

  # --- Bureau GNOME : réglages déclarés (dconf) -------------------------------
  # Seules les clés listées ici sont réécrites à chaque switch (un changement fait
  # dans Paramètres sur ces clés est perdu). Tout le reste se règle librement
  # dans Paramètres. Trouver le nom d'une clé : lancer `dconf watch /`, puis
  # changer le réglage dans l'interface.
  dconf.settings = {
    "org/gnome/shell" = {
      disable-user-extensions = false;
      enabled-extensions = [ pkgs.gnomeExtensions.appindicator.extensionUuid ];
    };
    # Disposition clavier de la session (garder cohérent avec
    # services.xserver.xkb.layout, qui ne sert qu'à la console et à GDM).
    "org/gnome/desktop/input-sources" = {
      sources = [ (lib.hm.gvariant.mkTuple [ "xkb" "us" ]) ];
    };
    # Super+T -> Ghostty
    "org/gnome/settings-daemon/plugins/media-keys" = {
      custom-keybindings = [
        "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/"
      ];
    };
    "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0" = {
      name = "Ghostty";
      command = "ghostty";
      binding = "<Super>t";
    };
  };

  # direnv + nix-direnv : charge un environnement de dev par projet (.envrc)
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  # --- Claude Code -----------------------------------------------------------
  # Paquet nixpkgs (non libre, autorisé par allowUnfree), mis à jour avec
  # `update`. Pas de `settings` ici : sinon ~/.claude/settings.json devient un
  # lien en lecture seule et les réglages faits dans Claude Code (/config,
  # « toujours autoriser ») ne peuvent plus être enregistrés.
  programs.claude-code.enable = true;

  # Même logique que system.stateVersion : ne pas changer après la 1re install.
  home.stateVersion = "26.11";

  programs.home-manager.enable = true;
}
