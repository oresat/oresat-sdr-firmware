#![no_std]
#![no_main]

use core::future;
use defmt::*;
use defmt_rtt as _;
use embassy_executor::Spawner;
//use cortex_m_rt::entry;
use embassy_stm32::mode::Blocking;
use embassy_stm32::spi;
use embassy_stm32::time::Hertz;
use embassy_stm32::{
    Config, Peri, bind_interrupts,
    can::*,
    gpio::{Level, Output, Speed},
    peripherals,
};
use embassy_time::{Duration, Ticker, Timer};
use embedded_can::{Id, StandardId};
use panic_probe as _;
// FDCAN1 has 2 interrupt lines which must be bound

// Manual: rm0456, pg 3023/3651
// https://www.st.com/resource/en/reference_manual/rm0456-stm32u5-series-armbased-32bit-mcus-stmicroelectronics.pdf
bind_interrupts!(struct Irqs {
    FDCAN1_IT0 => IT0InterruptHandler<peripherals::FDCAN1>;
    FDCAN1_IT1 => IT1InterruptHandler<peripherals::FDCAN1>;
});

#[embassy_executor::main]
async fn main(spawner: Spawner) {
    let mut config = Config::default();
    {
        use embassy_stm32::rcc::*;
        config.rcc.hsi = true;
        config.rcc.pll1 = Some(Pll {
            source: PllSource::HSI,
            prediv: PllPreDiv::DIV1,  // 16 MHz
            mul: PllMul::MUL10,       // VCO = 16 × 10 = 160 MHz
            divp: None,               // unused
            divq: Some(PllDiv::DIV4), // 40 MHz FDCAN kernel clock
            divr: Some(PllDiv::DIV1), // 160 MHz for the CPU
        });

        config.rcc.sys = Sysclk::PLL1_R;
        config.rcc.mux.fdcan1sel = mux::Fdcansel::PLL1_Q;
    }

    let board = embassy_stm32::init(config);
    let cfg = CanConfigurator::new(board.FDCAN1, board.PA11, board.PA12, Irqs);
    let id = Id::Standard(StandardId::new(0x6).unwrap());
    // PIN naming
    let cs = board.PA4;
    let sck = board.PA5;
    let miso = board.PA6;
    let mosi = board.PA7;
    let mut spi_config = spi::Config::default();
    spi_config.frequency = Hertz(100_000);
    let spi = spi::Spi::new_blocking(board.SPI1, sck, mosi, miso, spi_config);
    // Mutable spi configuration with default attributes
    // The exact frequency does not matter for this example, change this as needed for your hardware

    //let mut chip_select = Output::new(cs, Level::High, Speed::VeryHigh);
    spawner.spawn(can_task(id, cfg).unwrap());
    spawner.spawn(led_task(board.PC13).unwrap());
    spawner.spawn(spi_task(spi).unwrap());
    // keep main alive
    future::pending::<()>().await;
}

// TODO: Implement the following:
// Receive commands on CAN and send out status and diagnostics
#[embassy_executor::task]
async fn can_task(id: Id, mut cfg: CanConfigurator<'static>) {
    cfg.set_bitrate(9000);
    let mut can = cfg.start(OperatingMode::NormalOperationMode);

    let frame = Frame::new(frame::Header::new(id, 8, false), &[0x88; 8]).unwrap();
    info!(
        "frame id = {:?}, frame data = {:?}",
        frame.header(),
        frame.raw_data()
    );
    let mut i = 0;
    loop {
        // write frame into buffer
        can.write(&frame).await;
        Timer::after_millis(500).await;

        i += 1;
        if i > 50 {
            break;
        }
    }
}


// TODO: Implement the following:
// Transmit SPI frames when commanded over CAN
#[embassy_executor::task]
async fn spi_task(mut spi: spi::Spi<'static, Blocking, spi::mode::Master>) {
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