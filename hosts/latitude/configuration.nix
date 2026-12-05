# =============================================================================
# Configuration SYSTÈME (tout ce qui demande root).
# Doc de chaque option : https://search.nixos.org/options
# Appliquer : sudo nixos-rebuild switch --flake ~/Repos/nix-config#latitude
# =============================================================================
{ config, pkgs, ... }:

{
  # --- Démarrage --------------------------------------------------------------
  boot.loader.systemd-boot.enable = true;       # bootloader UEFI simple
  boot.loader.systemd-boot.configurationLimit = 10; # nb de générations dans le menu
  boot.loader.efi.canTouchEfiVariables = true;
  boot.kernelPackages = pkgs.linuxPackages_latest; # noyau récent (bon pour Alder Lake)

  # --- Réseau -----------------------------------------------------------------
  networking.hostName = "latitude";
  networking.networkmanager.enable = true;      # WiFi géré depuis Plasma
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

  # --- Bureau : KDE Plasma 6 --------------------------------------------------
  services.displayManager.sddm.enable = true;
  services.displayManager.sddm.wayland.enable = true;
  services.desktopManager.plasma6.enable = true;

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
  services.power-profiles-daemon.enable = true; # profils d'énergie dans Plasma
  hardware.graphics.enable = true;              # accélération GPU Intel Iris Xe

  # YubiKey
  services.pcscd.enable = true;
  services.udev.packages = [ pkgs.yubikey-personalization ];

  # --- Utilisateur ------------------------------------------------------------
  users.users.laubriet = {
    isNormalUser = true;
    description = "Lucas Aubriet";
    extraGroups = [ "wheel" "networkmanager" "docker" "incus-admin" "wireshark" ];
    shell = pkgs.fish;
  };

  # --- Programmes système -----------------------------------------------------
  programs.fish.enable = true;                  # requis pour l'utiliser comme shell de login
  programs.firefox.enable = true;
  programs.wireshark.enable = true;
  programs.wireshark.package = pkgs.wireshark;  # version GUI

  services.flatpak.enable = true;               # Zen Browser, etc. via Flathub

  # --- Virtualisation / conteneurs -------------------------------------------
  virtualisation.docker.enable = true;
  virtualisation.incus.enable = true;
  networking.nftables.enable = true;            # requis par incus

  # Paquets disponibles pour TOUS les utilisateurs (garder minimal ;
  # les outils perso vont dans home/laubriet.nix).
  environment.systemPackages = with pkgs; [
    git
    vim
    wget
    curl
  ];

  # --- Nix lui-même -----------------------------------------------------------
  nixpkgs.config.allowUnfree = true;            # Spotify, Slack, Postman...
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;                 # déduplique /nix/store
    trusted-users = [ "root" "laubriet" ];
  };
  nix.gc = {
    automatic = true;                           # nettoie les vieilles générations
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  # Version NixOS de la PREMIÈRE install. Ne pas changer après (sert aux
  # migrations de données d'état). Ce n'est PAS la version des paquets.
  system.stateVersion = "26.11";
}
