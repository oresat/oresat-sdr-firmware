#![no_std]
#![no_main]

use core::future;
use defmt::*;
use defmt_rtt as _;
use embassy_executor::Spawner;
use embassy_stm32::mode;
use embassy_stm32::spi;
use embassy_stm32::time::Hertz;
use embassy_stm32::usb::In;
use embassy_stm32::{
    Config, Peri,
    gpio::{Level, Output, Speed},
    peripherals,
};
use embassy_time::{Duration, Ticker};
use panic_probe as _;

#[embassy_executor::main]
async fn main(spawner: Spawner) {
    let board = embassy_stm32::init(Config::default());

    // PIN naming
    let cs = board.PA4;
    let sck = board.PA5;
    let miso = board.PA6;
    let mosi = board.PA7;

    let mut spi_config = spi::Config::default();
    spi_config.frequency = Hertz(100_000);

    let spi = spi::Spi::new_blocking(board.SPI1, sck, mosi, miso, spi_config);

    //let mut chip_select = Output::new(cs, Level::High, Speed::VeryHigh);
    spawner.spawn(led_task(board.PC13).unwrap());
    spawner.spawn(spi_task(spi).unwrap());

    // keep main alive
    future::pending::<()>().await;
}

// TODO: Implement the following
// * Provide a interface on the outside as a SPI register bank to peers aka the C3 and the FPGA
//   with status reporting stored as a "SPI register".
//   Possibly set up two separate SPI buses one which we are the master, and one we are the slave
// * Transmit, Receive SPI frames of raw data from the FPGAs; if needed unpack/pack them as USLP
// * Control frontend peripherals when commanded over SPI from the C3
// * Set the AT86RF215 registers according to what is sent by the C3, though the C3 should probably set them?
//   Lets do everything else and see how feasible it is to also control the AT86
//   If we choose to do so we must report detailed errors about the AT86 to the C3

// Structs for each peripheral
// External read for all values, write for explicitly specified values. Internally we can do whatever
// Should writes be constrained to a source?

// We are limited to half-duplex in hardware, we should enforce it as such
#[derive(Default, Debug)]
enum RadioState {
    Transmitting,
    Receiving,
    Idle,
    #[default]
    Off,
}


#[derive(Default, Debug)]
enum FPGAState {
    Transmitting,
    Receiving,
    Idle,
    #[default]
    Off,
}

// read only struct ofc, all state will be contained here (I think?)
#[derive(Default, Debug)]
struct InternalStatus {
    radio_state: RadioState,
    fpga_state: FPGAState,
}

#[derive(Debug)]
struct Frontend {
    uhf_enable: bool,
    radio_enable: bool,
    uhf_pa_enable: bool,
    uhf_tot_ok: bool, // Read only
    uhf_tot_clear: bool,
}

impl Default for Frontend {
    fn default() -> Self {
        Self {
            uhf_enable: false,
            radio_enable: false,
            uhf_pa_enable: false,
            uhf_tot_ok: true,
            uhf_tot_clear: false,
        }
    }
}

#[derive(Default, Debug)]
struct Fpga {
    payload_buf: [u8; 8], // not sure about how to do this just yet
}

#[derive(Default, Debug)]
struct SpiBank {
    internal_status: InternalStatus,
    fpga: Fpga,
    frontend: Frontend,
}

#[embassy_executor::task]
async fn spi_task(mut spi: spi::Spi<'static, mode::Blocking, spi::mode::Master>) {
    // init spi
    // init registers // should probably state there default values
    let spibank: SpiBank = SpiBank::default();
    // ready state, send irq to C3?
    // act on command
    // revert back to ready state
    loop {
        let mut buf: [u8; 4] = [0xDE, 0xAD, 0xBE, 0xEF];

        // Error logging
        if let Err(e) = spi.blocking_transfer_in_place(&mut buf) {
            error!("SPI Error: {:?}", e);
        }
        info!("Raw buffer: {=[u8]:x}", buf);

        // Delay so we wont flood the console
        cortex_m::asm::delay(1_000_000);
    }
}

// blink blink
#[embassy_executor::task]
async fn led_task(led: Peri<'static, peripherals::PC13>) {
    let mut led = Output::new(led, Level::Low, Speed::High);
    let mut ticker = Ticker::every(Duration::from_secs(1));

    loop {
        led.toggle();
        ticker.next().await;
    }
}
