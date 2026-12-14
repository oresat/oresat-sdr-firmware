default:
    just --list

build:
  cargo build

run:
  cargo run

flash:
  cargo embed --chip STM32U545RE

debug:
  cargo embed --chip STM32U545RE with_gdb --bin main

can-up iface="can0" bitrate="250000":
    sudo ip link set {{iface}} down
    sudo ip link set {{iface}} type can bitrate {{bitrate}}
    sudo ip link set {{iface}} up

can-dump iface="can0":
    candump {{iface}}