# /// script
# requires-python = ">=3.15"
# dependencies = [
#     "marimo>=0.23.11",
# ]
# ///

import marimo

__generated_with = "0.25.2"
app = marimo.App()


@app.cell
def _():
    clock_rate = 800e6
    iq_bit_res = 14
    samp_rate = int(4e6) #seconds
    # 4mb? buffer???

    # what is the min samp/symbol for QPSK?,
    return (samp_rate, clock_rate)


@app.cell(hide_code=True)
def _(mo):
    mo.md(r"""
    $\alpha$
    """)
    return



@app.cell
def _(samp_rate, clock_rate):
    # in a second
    buffer_clks = samp_rate/32 #lets say in one clock we can move 32bits
    print(buffer_clks)

    # filter decimation
    dec_rate = 10
    dec_samps = samp_rate/dec_rate

    # lets ignore the time it takes to filter and decimate

    modulation_clks = clock_rate/(dec_samps)

    print("clks to demod decimated samps", modulation_clks)

    samp_p_symb = 8
    bit_rate = 1e6

    print(samp_rate/(samp_p_symb * bit_rate))

    return


@app.cell
def _():
    return


if __name__ == "__main__":
    app.run()
