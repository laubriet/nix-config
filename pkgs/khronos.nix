# khronos-go : l'appli de feuilles de temps Mapgears (icône dans la zone de notification).
#
# Le build par défaut affiche l'interface dans sa propre fenêtre : un processus
# enfant qui charge WebKitGTK 4.1 avec dlopen (sans cgo). NixOS n'a pas de
# /usr/lib : les dossiers des bibliothèques sont donc inscrits dans le binaire
# (window.LibDirs) plutôt que passés par LD_LIBRARY_PATH, qui fuirait vers rsync,
# ssh et le navigateur. liteBuild = true construit la variante navigateur seul.
{ lib
, buildGoModule
, webkitgtk_4_1
, gtk3
, glib
, src
, liteBuild ? false
}:

buildGoModule {
  pname = "khronos" + lib.optionalString liteBuild "-lite";
  version = "0.9-dev";
  inherit src;
  # À recalculer si les dépendances Go de khronos-go changent : mettre
  # lib.fakeHash, construire, et recopier le hash affiché par l'erreur.
  vendorHash = "sha256-RGteD/wyMqYrCqtY750thE+T7KfjudYc1EjTtIc1f1w=";
  subPackages = [ "cmd/khronos" ];
  env.CGO_ENABLED = "0";
  tags = lib.optional liteBuild "lite";
  ldflags = [ "-s" "-w" ] ++ lib.optional (!liteBuild)
    "-X mapgears.com/khronos/internal/window.LibDirs=${lib.makeLibraryPath [ webkitgtk_4_1 gtk3 glib ]}";
  meta.mainProgram = "khronos";
}
