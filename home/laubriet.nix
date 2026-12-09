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
    # (Obsidian, Spotify et Zen Browser : Flatpak, voir services.flatpak plus bas)
    vscodium
    ungoogled-chromium

    # --- Bureau GNOME (installation minimale, voir configuration.nix) ---
    nautilus            # Fichiers
    loupe               # images
    papers              # PDF
    gnome-text-editor
    gnome-calculator
    file-roller         # archives (zip, tar...)
    baobab              # analyse de l'espace disque
    # Extensions GNOME (activées plus bas dans dconf.settings ; GSConnect est
    # installé par le module système programs.kdeconnect)
    gnomeExtensions.appindicator         # icônes de la barre système (Slack, etc.)
    gnomeExtensions.clipboard-indicator  # historique du presse-papiers
    gnomeExtensions.tiling-shell         # tuilage des fenêtres par dispositions
    gnomeExtensions.dash-to-dock         # dock permanent (à gauche)
    gnomeExtensions.now-playing-card      # Spotify dans la barre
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

  # --- Flatpak (nix-flatpak) -------------------------------------------------
  # Applis Flathub déclarées ici, installées pour l'utilisateur (`flatpak --user`)
  # par le service flatpak-managed-install à chaque switch. Retirer une appli de
  # la liste la désinstalle. Les Flatpaks installés à la main hors de cette liste
  # sont laissés tranquilles (uninstallUnmanaged = false par défaut).
  # Le remote flathub est ajouté automatiquement. Trouver un identifiant :
  # https://flathub.org ou `flatpak search <nom>`.
  # Flatpak lui-même est activé côté système (services.flatpak.enable).
  services.flatpak = {
    packages = [
      "com.spotify.Client"     # Spotify
      "app.zen_browser.zen"    # Zen Browser
      # Obsidian : Flatpak et non nixpkgs. Le paquet nixpkgs lance Obsidian avec
      # l'Electron de nixpkgs (45), plus récent que celui qu'il embarque : erreur
      # au démarrage (« reading 'origin' », main.js). Config : ~/.var/app/md.obsidian.Obsidian.
      "md.obsidian.Obsidian"
    ];
    # Spotify (CEF/Chromium) en Wayland natif dessine lui-même un cadre de
    # fenêtre générique (bordures moches). Sans socket Wayland, il passe par
    # XWayland et GNOME (mutter) dessine la vraie barre de titre Adwaita.
    overrides."com.spotify.Client".Context.sockets = [ "x11" "!wayland" "!fallback-x11" ];
    # Sans ça, les Flatpaks ne sont jamais mis à jour (nh os switch ne le fait pas).
    update.auto = {
      enable = true;
      onCalendar = "weekly";
    };
  };

  # --- Git -------------------------------------------------------------------
  programs.git = {
    enable = true;
    settings = {
      user.name = "Lucas Aubriet";
      init.defaultBranch = "main";
      # Dépôts Phabricator Mapgears : passer par SSH (clé de l'utilisateur) au lieu de https.
      url."ssh://git@proj.mapgears.com/".insteadOf = "https://proj.mapgears.com/";
    };
    # Emails hors du repo (public) : écrits à la main dans des fichiers locaux non
    # versionnés (voir README). Un fichier absent est ignoré par git sans erreur.
    includes = [
      { path = "~/.config/git/identity"; }   # email perso, par défaut
      # Dépôts Mapgears (remote sur proj.mapgears.com, ssh ou https) : email de travail.
      # Placés après : la dernière valeur lue l'emporte.
      { path = "~/.config/git/identity-mapgears";
        condition = "hasconfig:remote.*.url:ssh://git@proj.mapgears.com/**"; }
      { path = "~/.config/git/identity-mapgears";
        condition = "hasconfig:remote.*.url:https://proj.mapgears.com/**"; }
    ];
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

  # --- Conteneurs (Podman) ---------------------------------------------------
  # `podman login` (et `docker login`) écrit par défaut dans /run/user/<uid>,
  # vidé au redémarrage. Ce fichier persistant garde les connexions aux
  # registres (hors du repo, droits 600, mots de passe en base64).
  home.sessionVariables.REGISTRY_AUTH_FILE = "${config.xdg.configHome}/containers/auth.json";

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

  # --- Applis au démarrage de session ----------------------------------------
  # Fichiers .desktop copiés dans ~/.config/autostart. La liste est fusionnée
  # avec celle de home/mapgears.nix (Slack, khronos).
  xdg.autostart.entries = [
    "${pkgs.ungoogled-chromium}/share/applications/chromium-browser.desktop"
  ];

  # --- Bureau GNOME : réglages déclarés (dconf) -------------------------------
  # Toute la configuration GNOME est déclarée ici. Chaque clé listée est
  # réécrite à chaque switch : un changement fait dans Paramètres sur ces clés
  # est perdu au prochain switch -> modifier ici plutôt. Trouver le nom d'une
  # clé : lancer `dconf watch /`, changer le réglage dans l'interface, puis
  # recopier la clé ici.
  dconf.settings = {
    "org/gnome/shell" = {
      disable-user-extensions = false;
      enabled-extensions = with pkgs.gnomeExtensions; [
        appindicator.extensionUuid
        clipboard-indicator.extensionUuid
        tiling-shell.extensionUuid
        dash-to-dock.extensionUuid
        gsconnect.extensionUuid
        now-playing-card.extensionUuid
      ];
      # Applis épinglées dans le dash, dans l'ordre. Ce sont les noms des
      # fichiers .desktop (`ls /etc/profiles/per-user/laubriet/share/applications`).
      favorite-apps = [
        "slack.desktop"
        "com.mitchellh.ghostty.desktop"
        "md.obsidian.Obsidian.desktop"
        "codium.desktop"
        "chromium-browser.desktop"
        "com.spotify.Client.desktop"   # Flatpak
      ];
    };
    # Dash to Dock : dock à gauche. Super+1..9 lance toujours les applis épinglées.
    "org/gnome/shell/extensions/dash-to-dock" = {
      dock-position = "LEFT";
      # Libère des raccourcis pris par Dash to Dock, utilisés plus bas :
      shortcut = [ ];             # Super+Q (afficher le dock) -> fermer la fenêtre
      app-shift-hotkey-1 = [ ];   # Super+Maj+1..4 (nouvelle fenêtre de l'appli N)
      app-shift-hotkey-2 = [ ];   #   -> envoyer la fenêtre vers l'espace N
      app-shift-hotkey-3 = [ ];
      app-shift-hotkey-4 = [ ];
    };
    # Now Playing Card (Spotify dans la barre) : seules les valeurs qui
    # diffèrent du défaut (schéma org.gnome.shell.extensions.nowplaying).
    "org/gnome/shell/extensions/nowplaying" = {
      cover-size = "large";          # pochette d'album en grand
      equalizer-style = "rainbow";   # icône de l'égaliseur multicolore
      show-spectrum = true;          # analyseur de spectre dans la carte
      spectrum-shape = "ribbon";     # spectre en ruban
      spectrum-text = "title";       # titre du morceau à côté du spectre
    };

    # --- Interface et fenêtres ---
    "org/gnome/desktop/interface" = {
      show-battery-percentage = true;       # % de batterie dans la barre du haut
    };
    "org/gnome/desktop/wm/preferences" = {
      button-layout = "appmenu:minimize,maximize,close";
    };
    # Corbeille et fichiers temporaires supprimés après 30 jours
    "org/gnome/desktop/privacy" = {
      remove-old-trash-files = true;
      remove-old-temp-files = true;
      old-files-age = lib.hm.gvariant.mkUint32 30;
    };

    # --- Raccourcis clavier ---
    # Super+1..9 = applis épinglées (par défaut), d'où Ctrl+Alt+chiffre pour
    # changer d'espace de travail et Super+Maj+chiffre pour y envoyer une fenêtre.
    "org/gnome/desktop/wm/keybindings" = {
      close = [ "<Super>q" "<Alt>F4" ];
      # Alt+Tab passe d'une fenêtre à l'autre (et non d'une appli à l'autre)
      switch-windows = [ "<Alt>Tab" ];
      switch-windows-backward = [ "<Shift><Alt>Tab" ];
      switch-applications = [ "<Super>Tab" ];
      switch-applications-backward = [ "<Shift><Super>Tab" ];
      switch-to-workspace-1 = [ "<Control><Alt>1" ];
      switch-to-workspace-2 = [ "<Control><Alt>2" ];
      switch-to-workspace-3 = [ "<Control><Alt>3" ];
      switch-to-workspace-4 = [ "<Control><Alt>4" ];
      move-to-workspace-1 = [ "<Super><Shift>1" ];
      move-to-workspace-2 = [ "<Super><Shift>2" ];
      move-to-workspace-3 = [ "<Super><Shift>3" ];
      move-to-workspace-4 = [ "<Super><Shift>4" ];
    };
    # Disposition clavier de la session (garder cohérent avec
    # services.xserver.xkb.layout, qui ne sert qu'à la console et à GDM).
    "org/gnome/desktop/input-sources" = {
      sources = [ (lib.hm.gvariant.mkTuple [ "xkb" "us" ]) ];
      # Caps Lock = touche Compose pour les accents : Caps ' e -> é, Caps ` a -> à,
      # Caps ^ e -> ê, Caps " e -> ë, Caps , c -> ç, Caps < < -> «, Caps o e -> œ.
      xkb-options = [ "compose:caps" ];
    };
    # Super+E -> dossier personnel (Nautilus), Super+T -> Ghostty
    "org/gnome/settings-daemon/plugins/media-keys" = {
      home = [ "<Super>e" ];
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
