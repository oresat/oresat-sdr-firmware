# OreSat SDR Firmware

Firmware and Gateware repo for the OreSat SDR

Currently, a WIP Capstone Project

## Dependencies

Optional QOL dependencies for development
- just, command runner
- nix, managing dev env

### Firmware developement
- rust toolchain
- probe-rs
- cargo-binutils

### Gateware development
- Yosys
- Project IceStorm,
- nextpnr
- libftdi (optional, if you have ftdi chip)


If you're using nix, run `nix develop .` to enter the dev env

Before flashing ensure you have the udev rules needed for whatever probe you are using.

See the [probe-rs website](https://probe.rs/docs/getting-started/probe-setup/) for more information.

## Building, Running, and Debug

To build the project you can run

```
cargo build
```

To flash the program onto a STM32U545RE nucleo dev board
```
cargo run
```

To flash the program, halt, and start a gdb remote server
```
cargo embed --chip STM32U545RE with_gdb
```