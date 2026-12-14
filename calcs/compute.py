iq_bit_res = 14
samp_rate = int(4e6) #seconds
# 4mb? buffer???
clock_rate = 800e6

# what is the min samp/symbol for QPSK?,

buffer_clks = samp_rate/(32) # lets say in one clock we can move 32bits

print("clks to buffer in the samples", buffer_clks)
# filter decimation
dec_rate = 10
dec_samps = samp_rate/dec_rate

# lets ignore the time it takes to filter and decimate

modulation_clks = clock_rate/(dec_samps)

print("clks to demod decimated samps", modulation_clks)


samp_p_symb = 8
bit_rate = 1e6