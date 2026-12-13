{
  description = "Clash of Clans war monitoring for Telegram channels";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [
          python3 # fallback interpreter; uv run prefers the project .venv
          uv      # run/test/build/i18n targets; owns the virtualenv
          ruff    # the lint target; uvx's downloaded ruff does not run on NixOS
        ];
      };
    };
}
