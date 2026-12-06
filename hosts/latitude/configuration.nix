# =============================================================================
# Configuration SYSTÈME (tout ce qui demande root).
# Doc de chaque option : https://search.nixos.org/options
# Appliquer : sudo nixos-rebuild switch --flake ~/Repos/nix-config#latitude
# =============================================================================
{ config, lib, pkgs, ... }:

{
  # --- Démarrage --------------------------------------------------------------
  # Secure Boot via lanzaboote : remplace systemd-boot (même menu, mêmes
  # générations) mais signe noyau + initrd avec NOS clés. Indispensable pour que
  # le déverrouillage LUKS par TPM2 soit sûr. Mise en place : voir README.
  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";               # clés Secure Boot (lisibles par root seul)
    autoGenerateKeys.enable = true;             # crée les clés au 1er boot (installe non signé avant)
    configurationLimit = 10;                    # nb de générations dans le menu
  };
  boot.loader.efi.canTouchEfiVariables = true;

  # Disque : partitions, LUKS2 et btrfs décrits dans disko.nix.
  # Déverrouillage : aucune option ici. systemd essaie automatiquement chaque
  # méthode enregistrée dans l'en-tête LUKS : TPM2 (silencieux), puis clé de
  # récupération (tapée à l'invite) si le TPM refuse. Enrôlement : voir README.
  boot.kernelPackages = pkgs.linuxPackages_latest; # noyau récent (bon pour Alder Lake)

  # Swap compressé en RAM, utilisé en premier (priorité plus haute). Le fichier
  # swap de 40 Go (disko.nix, /swap) sert surtout à l'hibernation : systemd
  # mémorise son emplacement dans une variable EFI, pas besoin de resume=.
  zramSwap.enable = true;

  # --- btrfs ------------------------------------------------------------------
  # Vérifie chaque mois les sommes de contrôle de toutes les données (détecte
  # la corruption silencieuse).
  services.btrfs.autoScrub = {
    enable = true;
    fileSystems = [ "/" ];                      # un seul système de fichiers (tous les sous-volumes)
  };

  # Snapshots automatiques de /home (lecture seule, dans /home/.snapshots).
  # Récupérer un fichier : le copier depuis /home/.snapshots/<n>/snapshot/...
  # Lister : `snapper -c home list`.
  services.snapper = {
    persistentTimer = true;                     # rattrape le snapshot manqué si le PC était éteint
    configs.home = {
      SUBVOLUME = "/home";
      ALLOW_USERS = [ "laubriet" ];             # snapper utilisable sans sudo
      TIMELINE_CREATE = true;                   # un snapshot par heure
      TIMELINE_CLEANUP = true;                  # rotation :
      TIMELINE_LIMIT_HOURLY = 24;
      TIMELINE_LIMIT_DAILY = 7;
      TIMELINE_LIMIT_WEEKLY = 4;
      TIMELINE_LIMIT_MONTHLY = 0;
      TIMELINE_LIMIT_YEARLY = 0;
    };
  };

  # --- Réseau -----------------------------------------------------------------
  networking.hostName = "latitude";
  networking.networkmanager.enable = true;      # WiFi géré depuis le menu système GNOME
  networking.firewall.enable = true;

  # --- Langue / heure / clavier -------------------------------------------------
  time.timeZone = "America/Toronto";
  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = {
    LC_TIME = "fr_CA.UTF-8";
    LC_MONETARY = "fr_CA.UTF-8";
    LC_MEASUREMENT = "fr_CA.UTF-8";
    LC_PAPER = "fr_CA.UTF-8";
  };
  # Disposition clavier (X11/Wayland + console). Changer en "ca" pour canadien-français.
  services.xserver.xkb.layout = "us";
  console.useXkbConfig = true;

  # --- Bureau : GNOME ---------------------------------------------------------
  # GNOME Shell (Wayland, XWayland pour les applis X11). Le module active aussi
  # gnome-keyring (mots de passe enregistrés) et gcr-ssh-agent (agent SSH de la
  # session) : ne pas ajouter d'autre agent SSH.
  services.desktopManager.gnome.enable = true;
  services.displayManager.gdm.enable = true;          # écran de connexion (Wayland)
  # Installation minimale : pas des ~25 applis GNOME par défaut (Web, Cartes,
  # Musique, Console...). Les applis voulues sont listées dans home/laubriet.nix.
  services.gnome.core-apps.enable = false;
  environment.gnome.excludePackages = [ pkgs.gnome-tour ];  # visite guidée au 1er login
  programs.gnome-disks.enable = true;                 # Disques (formatage USB, SMART) : module système
  # Réglages du bureau : app Paramètres, sauf quelques clés déclarées dans
  # home/laubriet.nix (dconf.settings).

  # Apps Chromium/Electron (Chromium, VSCodium, Slack, Obsidian...) en Wayland
  # natif au lieu de XWayland : texte net avec mise à l'échelle fractionnaire.
  environment.sessionVariables.NIXOS_OZONE_WL = "1";

  # --- Thème unifié : Stylix ---------------------------------------------------
  # Une palette + des polices appliquées partout : GTK, Qt, Ghostty, fish, starship,
  # bat, fzf, btop, console, Chromium... Liste des palettes :
  #   ls $(nix build --no-link --print-out-paths nixpkgs#base16-schemes)/share/themes
  stylix = {
    enable = true;
    base16Scheme = "${pkgs.base16-schemes}/share/themes/catppuccin-mocha.yaml";
    polarity = "dark";
    fonts = {
      # Nerd Font : nécessaire pour les icônes de eza et starship.
      monospace = { package = pkgs.nerd-fonts.jetbrains-mono; name = "JetBrainsMono Nerd Font"; };
      sansSerif = { package = pkgs.noto-fonts; name = "Noto Sans"; };
      serif = { package = pkgs.noto-fonts; name = "Noto Serif"; };
      emoji = { package = pkgs.noto-fonts-color-emoji; name = "Noto Color Emoji"; };
      sizes = { applications = 10; desktop = 10; popups = 10; terminal = 11; };
    };
    # Sous GNOME, Stylix choisirait la plateforme Qt "gnome", qu'il ne gère pas
    # encore (warning) : on force qtct, la seule qu'il thème.
    targets.qt.platform = lib.mkForce "qtct";
  };

  # --- Son, Bluetooth, impression, firmware ------------------------------------
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };
  hardware.bluetooth.enable = true;
  services.printing.enable = true;
  services.fwupd.enable = true;                 # mises à jour BIOS Dell via fwupd
  services.power-profiles-daemon.enable = true; # profils d'énergie (menu système GNOME)
  hardware.graphics.enable = true;              # accélération GPU Intel Iris Xe
  # VA-API (décodage vidéo matériel) : le module nixos-hardware installe déjà les
  # pilotes ; Iris Xe (Gen12) n'a besoin que de intel-media-driver (iHD).
  hardware.intelgpu.vaapiDriver = "intel-media-driver";
  services.thermald.enable = true;              # gestion thermique Intel (CPU série U)

  # YubiKey : pcscd pour PIV/OpenPGP/OATH (ykman, Yubico Authenticator) ;
  # FIDO2/U2F fonctionne sans config (règles udev systemd).
  services.pcscd.enable = true;
  services.udev.packages = [ pkgs.yubikey-personalization ];

  # --- Utilisateur ------------------------------------------------------------
  users.users.laubriet = {
    isNormalUser = true;
    description = "Lucas Aubriet";
    extraGroups = [ "wheel" "networkmanager" "incus-admin" "wireshark" ];
    shell = pkgs.fish;
  };

  # --- Programmes système -----------------------------------------------------
  programs.fish.enable = true;                  # requis pour l'utiliser comme shell de login
  programs.firefox.enable = true;
  programs.wireshark.enable = true;
  programs.wireshark.package = pkgs.wireshark;  # version GUI

  services.flatpak.enable = true;               # Zen Browser, etc. via Flathub

  # nix-ld : permet de lancer des binaires précompilés pour Linux "classique"
  # (extensions VSCodium, Python de uv, outils téléchargés...) qui cherchent
  # /lib64/ld-linux-x86-64.so.2. Bibliothèques courantes fournies par défaut.
  programs.nix-ld.enable = true;

  # --- Virtualisation / conteneurs -------------------------------------------
  # Podman à la place de Docker : sans démon, conteneurs rootless par défaut
  # (être dans le groupe docker = être root). Mêmes images, mêmes commandes.
  virtualisation.podman = {
    enable = true;
    dockerCompat = true;                        # `docker ...` -> podman
    defaultNetwork.settings.dns_enabled = true; # résolution des noms entre conteneurs (compose)
  };
  virtualisation.incus.enable = true;
  networking.nftables.enable = true;            # requis par incus

  # Paquets disponibles pour TOUS les utilisateurs (garder minimal ;
  # les outils perso vont dans home/laubriet.nix).
  environment.systemPackages = with pkgs; [
    git
    vim
    wget
    curl
    sbctl                                       # gestion des clés Secure Boot
  ];

  # --- Nix lui-même -----------------------------------------------------------
  nixpkgs.config.allowUnfree = true;            # Spotify, Slack, Obsidian...
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;                 # déduplique /nix/store
    trusted-users = [ "root" "laubriet" ];
  };

  # nh : surcouche de nixos-rebuild (diff des paquets avant d'appliquer, sortie
  # lisible). `nh os switch` utilise le flake ci-dessous (variable NH_FLAKE).
  # Son nettoyage remplace nix.gc (les deux ensemble = conflit).
  programs.nh = {
    enable = true;
    flake = "/home/laubriet/Repos/nix-config";
    clean = {
      enable = true;
      dates = "weekly";
      extraArgs = "--keep-since 14d --keep 5"; # garde toujours au moins 5 générations
    };
  };

  # Version NixOS de la PREMIÈRE install. Ne pas changer après (sert aux
  # migrations de données d'état). Ce n'est PAS la version des paquets.
  system.stateVersion = "26.11";
}
