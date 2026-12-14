{
  description = "Embassy embedded Rust dev shell";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    rust-overlay.url = "github:oxalica/rust-overlay";
  };

  outputs = { self, nixpkgs, rust-overlay, ... }:
      let
        pkgs = import nixpkgs {
          system = "x86_64-linux";
          overlays = [ rust-overlay.overlays.default ];
        };
        rustToolchain = pkgs.rust-bin.stable.latest.default.override {
          extensions = [
            "rust-src"
            "rust-analyzer"
            "llvm-tools"
          ];
          targets = [ "thumbv8m.main-none-eabihf" ];
        };
      in
      {
        devShells.x86_64-linux.default = pkgs.mkShell {
          packages = with pkgs; [
            rustToolchain
            probe-rs-tools
            flip-link
            cargo-binutils
            yosys
            nextpnr
            icestorm
          ];
        };
      };
}