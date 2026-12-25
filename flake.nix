{
  description = "Prebuilt PhiTeX binaries";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  };

  outputs =
    { self, nixpkgs, ... }:
    let
      version = "1.0.5";

      sources = {
        x86_64-linux = {
          asset = "phitex-x86_64-linux.tar.gz";
          hash = "sha256-iZw8ybs1pUXd5zZfYC43ZZMzggfDrDbCcmOnrRQ9TZQ=";
        };
        aarch64-linux = {
          asset = "phitex-aarch64-linux.tar.gz";
          hash = "sha256-qlBwitDgxO6p3in+bFsnkIo9lpi8esDSR/001B2OeUE=";
        };
        aarch64-darwin = {
          asset = "phitex-aarch64-macos.tar.gz";
          hash = "sha256-B71apuVHkmxOy2JM0xlg/19ptLg2fTfTlypkoYAlRho=";
        };
      };

      systems = builtins.attrNames sources;
      forEachSystem = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      mkPhitex =
        pkgs:
        let
          inherit (pkgs) lib stdenv;
          source = sources.${stdenv.hostPlatform.system};
        in
        stdenv.mkDerivation {
          pname = "phitex";
          inherit version;

          src = pkgs.fetchurl {
            url = "https://github.com/accl-kaust/PhiTeX/releases/download/v${version}/${source.asset}";
            inherit (source) hash;
          };

          unpackPhase = ''
            runHook preUnpack
            mkdir source
            cd source
            tar xzf "$src"
            runHook postUnpack
          '';

          nativeBuildInputs = [
            pkgs.installShellFiles
          ]
          ++ lib.optional stdenv.hostPlatform.isLinux pkgs.autoPatchelfHook;

          buildInputs = lib.optional stdenv.hostPlatform.isLinux stdenv.cc.cc.lib;

          dontConfigure = true;
          dontBuild = true;
          dontStrip = true;

          installPhase = ''
            runHook preInstall

            install -Dm755 phitex $out/bin/phitex

            runHook postInstall
          '';

          postInstall = lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
            ${lib.optionalString stdenv.hostPlatform.isLinux ''
              # autoPatchelfHook only runs in fixupPhase, but we need to execute the
              # binary here; the sandbox has no /lib/ld-linux-*.so.
              autoPatchelf $out/bin
            ''}
            $out/bin/phitex completions bash > completions.bash
            $out/bin/phitex completions zsh > completions.zsh
            $out/bin/phitex completions fish > completions.fish
            installShellCompletion --cmd phitex \
              --bash completions.bash \
              --zsh completions.zsh \
              --fish completions.fish
          '';

          nativeInstallCheckInputs = [
            pkgs.versionCheckHook
          ];
          doInstallCheck = true;
          versionCheckProgramArg = "--version";

          meta = {
            description = "Incremental TeX engine in Rust: byte-identical to pdfTeX, edits rebuild only what they affect";
            homepage = "https://phitex.org";
            changelog = "https://github.com/accl-kaust/PhiTeX/releases/tag/v${version}";
            license = lib.licenses.agpl3Only;
            mainProgram = "phitex";
            sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
            platforms = systems;
          };
        };
    in
    {
      packages = forEachSystem (pkgs: rec {
        default = phitex;
        phitex = mkPhitex pkgs;
      });

      overlays.default = final: _prev: {
        phitex = mkPhitex final;
      };
    };
}
