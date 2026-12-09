{
  description = "NixOS config de Lucas — Dell Latitude 5530, GNOME";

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
    nixos-hardware = {
        url = "github:NixOS/nixos-hardware/master";
        inputs.nixpkgs.follows = "nixpkgs";
    };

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

    # Flatpaks déclaratifs : services.flatpak.packages (home/laubriet.nix) installe
    # les applis Flathub listées et désinstalle celles retirées de la liste.
    nix-flatpak.url = "github:gmodena/nix-flatpak/v0.8.0";

    # Sources de khronos-go (feuilles de temps Mapgears, dépôt privé) : construit
    # par pkgs/khronos.nix. flake = false : on ne prend que le code source.
    # Accès par la clé SSH de l'utilisateur. URL ssh directe (et non https + réécriture
    # git de home/laubriet.nix) : la réécriture n'existe qu'après un switch.
    khronos-go = {
      url = "git+ssh://git@proj.mapgears.com/diffusion/KHRONOSGO/";
      flake = false;
    };
  };

  # ---------------------------------------------------------------------------
  # OUTPUTS : ce que le flake produit. Ici, une machine NixOS nommée "latitude".
  # On la construit avec : sudo nixos-rebuild switch --flake .#latitude
  # ---------------------------------------------------------------------------
  outputs = { self, nixpkgs, home-manager, nixos-hardware, disko, lanzaboote, stylix, nix-index-database, nix-flatpak, ... }@inputs: {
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
          # Rend les inputs du flake accessibles aux modules home-manager (`inputs.khronos-go`).
          home-manager.extraSpecialArgs = { inherit inputs; };
          # Modules home-manager supplémentaires (options programs.nix-index,
          # services.flatpak.packages...).
          home-manager.sharedModules = [
            nix-index-database.homeModules.nix-index
            nix-flatpak.homeManagerModules.nix-flatpak
          ];
          home-manager.users.laubriet = import ./home/laubriet.nix;
        }
      ];
    };
  };
}
