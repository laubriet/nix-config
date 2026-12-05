{
  description = "NixOS config de Lucas — Dell Latitude 5530, KDE Plasma 6";

  # ---------------------------------------------------------------------------
  # INPUTS : les dépendances du flake. Leurs versions exactes sont figées dans
  # flake.lock -> même résultat sur n'importe quelle machine, n'importe quand.
  # `nix flake update` met à jour flake.lock.
  # ---------------------------------------------------------------------------
  inputs = {
    # Collection de paquets + modules NixOS (branche stable).
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

    # home-manager : gère la config de l'utilisateur (dotfiles, paquets perso).
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      # Utilise le même nixpkgs que le système (évite deux copies).
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Réglages matériels communautaires (CPU Intel, laptop, SSD...).
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    # Partitionnement déclaratif : disko formate le disque d'après hosts/latitude/disko.nix
    # et génère les fileSystems / LUKS / swap correspondants.
    disko = {
      url = "github:nix-community/disko/v1.13.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Secure Boot (signe le noyau/initrd avec nos propres clés).
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Config KDE Plasma déclarative (raccourcis, panneaux, réglages...).
    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    # Thème unifié (couleurs, polices, curseur) appliqué à toutes les apps.
    stylix = {
      url = "github:nix-community/stylix/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Index pré-calculé des fichiers de nixpkgs : `nix-locate`, comma (`, cmd`)
    # et suggestion de paquet quand une commande est introuvable.
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # ---------------------------------------------------------------------------
  # OUTPUTS : ce que le flake produit. Ici, une machine NixOS nommée "latitude".
  # On la construit avec : sudo nixos-rebuild switch --flake .#latitude
  # ---------------------------------------------------------------------------
  outputs = { self, nixpkgs, home-manager, nixos-hardware, disko, lanzaboote, plasma-manager, stylix, nix-index-database, ... }: {
    nixosConfigurations.latitude = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        # Pas de module dédié Latitude 5530 dans nixos-hardware -> modules génériques.
        nixos-hardware.nixosModules.common-cpu-intel
        nixos-hardware.nixosModules.common-pc-laptop
        nixos-hardware.nixosModules.common-pc-ssd

        disko.nixosModules.disko             # partitionnement (hosts/latitude/disko.nix)
        lanzaboote.nixosModules.lanzaboote   # Secure Boot
        stylix.nixosModules.stylix           # thème (importe aussi son module home-manager)

        ./hosts/latitude/disko.nix
        ./hosts/latitude/hardware-configuration.nix
        ./hosts/latitude/configuration.nix

        # home-manager intégré comme module NixOS : un seul `nixos-rebuild`
        # applique système + config utilisateur.
        home-manager.nixosModules.home-manager
        {
          home-manager.useGlobalPkgs = true;    # réutilise nixpkgs du système (et allowUnfree)
          home-manager.useUserPackages = true;  # paquets installés dans /etc/profiles
          home-manager.backupFileExtension = "hm-backup"; # renomme les fichiers existants au lieu d'échouer
          # Modules home-manager supplémentaires (options programs.plasma, programs.nix-index...).
          home-manager.sharedModules = [
            plasma-manager.homeModules.plasma-manager
            nix-index-database.homeModules.nix-index
          ];
          home-manager.users.laubriet = import ./home/laubriet.nix;
        }
      ];
    };
  };
}
