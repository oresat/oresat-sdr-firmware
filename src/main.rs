#![no_std]
#![no_main]

use defmt::*;
use defmt_rtt as _;
use embassy_executor::Spawner;
//use cortex_m_rt::entry;
use embassy_stm32::rcc::{Pll, PllDiv, PllMul, PllPreDiv, PllSource, Sysclk, mux};
use embassy_stm32::{
    Config, bind_interrupts,
    can::{OperatingMode::NormalOperationMode, *},
    gpio::{Level, Output, Speed},
    peripherals,
};
use embassy_time::Timer;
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
async fn main(_spawner: Spawner) -> ! {
    let mut config = Config::default();
    {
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

    let mut cfg = CanConfigurator::new(board.FDCAN1, board.PA11, board.PA12, Irqs);

    cfg.set_bitrate(250_000);

    let mut can = cfg.start(NormalOperationMode);

    let mut led = Output::new(board.PC13, Level::Low, Speed::High);

    let id = Id::Standard(StandardId::new(0x6).unwrap());

    let frame = Frame::new(frame::Header::new(id, 8, false), &[0x88; 8]).unwrap();
    info!(
        "frame id = {:?}, frame data = {:?}",
        frame.header(),
        frame.raw_data()
    );
    loop {
        // write frame into buffer
        can.write(&frame).await;
        led.set_high();
        let _ = Timer::after_millis(500);

        led.set_low();
        let _ = Timer::after_millis(500);
    }
}