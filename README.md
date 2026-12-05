# nix-config

Configuration NixOS pour mon Dell Latitude 5530 (i7-1265U, Intel Iris Xe), bureau KDE Plasma 6.

## Structure

```
flake.nix                                  Point d'entrée : dépendances (inputs) + machine "latitude" (outputs)
flake.lock                                 Versions exactes figées des inputs (généré, à committer)
hosts/latitude/configuration.nix           Config système : boot, réseau, Plasma, son, utilisateur, docker...
hosts/latitude/hardware-configuration.nix  Disques/partitions — PLACEHOLDER, généré à l'installation
home/laubriet.nix                          Config utilisateur (home-manager) : paquets, git, shell fish
```

## Concepts clés NixOS

- **Déclaratif** : on ne fait plus `apt install`. On ajoute le paquet dans un fichier `.nix`, puis on reconstruit.
  Le système = exactement ce qui est décrit dans ce repo.
- **Générations** : chaque `nixos-rebuild switch` crée une nouvelle génération. L'ancienne reste disponible
  dans le menu de démarrage -> rollback trivial si quelque chose casse.
- **Flake** : `flake.lock` fige les versions de nixpkgs/home-manager -> reproductible.
- **home-manager** : gère `~` (dotfiles, paquets perso) de façon déclarative. Ici intégré au système,
  donc une seule commande applique tout.
- **/nix/store** : tous les paquets vivent là, isolés par hash. Plusieurs versions cohabitent sans conflit.

## Commandes du quotidien

```bash
# Appliquer la config (abréviation fish : rebuild)
sudo nixos-rebuild switch --flake ~/Repos/nix-config#latitude

# Tester sans rendre permanent (perdu au reboot)
sudo nixos-rebuild test --flake ~/Repos/nix-config#latitude

# Mettre à jour les versions (flake.lock), puis rebuild (abréviation fish : update)
nix flake update --flake ~/Repos/nix-config

# Revenir à la génération précédente
sudo nixos-rebuild switch --rollback

# Lister les générations
nixos-rebuild list-generations

# Essayer un paquet sans l'installer
nix shell nixpkgs#cowsay

# Chercher un paquet
nix search nixpkgs ripgrep     # ou https://search.nixos.org
```

Les nouveaux fichiers doivent être `git add` avant un rebuild (un flake ne voit que les fichiers suivis par git).

## Installation (plus tard)

1. Sauvegarder `~` (ssh, gnupg, kube, Repos, Documents...).
2. Booter l'ISO graphique NixOS 26.11, installer avec chiffrement LUKS, choisir Plasma.
3. Après le premier boot :
   ```bash
   nix-shell -p git gh
   git clone https://github.com/laubriet/nix-config ~/Repos/nix-config
   cp /etc/nixos/hardware-configuration.nix ~/Repos/nix-config/hosts/latitude/
   cd ~/Repos/nix-config && git add -A
   sudo nixos-rebuild switch --flake .#latitude
   ```
4. Ajouter Flathub pour Zen Browser :
   `flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo`

## TODO

- Email git dans `home/laubriet.nix`
- Disposition clavier (`us` ou `ca`) dans `configuration.nix`
- Configurer Plasma de façon déclarative (plasma-manager) quand je serai à l'aise
