{
  description = "karlsen.fr: a Hugo site and its discovery documents";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      # The same trees as the image, under ./result/<role>
      packages = forAllSystems (pkgs: {
        default = pkgs.stdenvNoCC.mkDerivation {
          name = "karlsen-fr";
          src = pkgs.lib.fileset.toSource {
            root = ./.;
            fileset = pkgs.lib.fileset.unions [ ./assets ./bin/build.sh ./config ./content ./layouts ./modules ];
          };
          nativeBuildInputs = [ pkgs.hugo ];
          buildPhase = ''
            export HUGO_CACHEDIR="$TMPDIR/hugo"
            sh bin/build.sh "$out"
          '';
          dontInstall = true;
        };
      });

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShellNoCC {
          packages = with pkgs; [
            hugo        # bin/build.sh, `hugo server`
            gnupg       # Key export, bin/gen_securitytxt.sh (gpg, gpg-wks-client)
            jq          # bin/gen_securitytxt.sh, bin/smoke-test.sh, bin/repo-settings.sh
            openssl     # bin/smoke-test.sh
            gh          # bin/repo-settings.sh
            actionlint  # The same linters as CI
            shellcheck
            yamllint
            zizmor
          ];
        };
      });

      formatter = forAllSystems (pkgs: pkgs.nixpkgs-fmt);
    };
}
