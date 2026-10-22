#******************************************************************************
# file:    tb_cocotb_up.py
#
# author:  JAY CONVERTINO
#
# date:    2025/03/04
#
# about:   Brief
# Cocotb test bench
#
# license: License MIT
# Copyright 2025 Jay Convertino
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to
# deal in the Software without restriction, including without limitation the
# rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
# sell copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in
# all copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
# FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
# IN THE SOFTWARE.
#
#******************************************************************************

import random
import itertools

import cocotb
from cocotb.clock import Clock
from cocotb.utils import get_sim_time
from cocotb.triggers import FallingEdge, RisingEdge, Timer, Event, ReadWrite
from cocotb.binary import BinaryValue
from PIL import Image
from PIL import GimpPaletteFile

# Function: random_bool
# Return a infinte cycle of random bools
#
# Returns: List
def random_bool():
  temp = []

  for x in range(0, 256):
    temp.append(bool(random.getrandbits(1)))

  return itertools.cycle(temp)

# Function: start_clock
# Start the simulation clock generator.
#
# Parameters:
#   dut - Device under test passed from cocotb test function
def start_clock(dut):
  cocotb.start_soon(Clock(dut.clk, 40, units="ns").start())

# Function: reset_dut
# Cocotb coroutine for resets, used with await to make sure system is reset.
async def reset_dut(dut):
  dut.rstn.value = 0
  await Timer(400, units="ns")
  dut.rstn.value = 1
  await Timer(40, units="ns")

# Function: vga_8bit_320
# Coroutine that is identified as a test routine. Output VGA using
# palette and 320x200 line doubled image at 70Hz refresh.
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def vga_8bit_320(dut):

    palette = None

    start_clock(dut)

    dut.mode_8bit.value = 1
    dut.mode_320p.value = 1
    dut.palette_data.value = 0
    dut.rd_data.value = 0

    await reset_dut(dut)

    with open("VGA_Palette.gpl", "rb") as fp:
      palette = bytearray(GimpPaletteFile.GimpPaletteFile(fp).getpalette()[0])
      # no idea the 1st 3 byte element looks to be the last one, so move it.
      for i in range(0, 3):
        temp = palette.pop(0)
        palette.append(temp)

    pixels = list(range(0, 256))

    pixels = pixels * 250
    
    pixles = bytearray(pixels)

    while(dut.vga_vsync.value.integer == 1):
      await RisingEdge(dut.clk)
      
      if dut.rd_addr_valid.value.integer:
        dut.rd_data.value = int.from_bytes(pixels[dut.rd_addr.value.integer*4:dut.rd_addr.value.integer*4+4], "little")
      
      if dut.palette_addr_valid.value.integer:
        dut.palette_data.value = int.from_bytes(palette[dut.palette_addr.value.integer*3:dut.palette_addr.value.integer*3+3], "big")
    
    #sync started, so lets wait till the frame is done
    await Timer(384, units="us")
      
    # await RisingEdge(dut.clk)
    # dut._log.info(f'FALLING EDGE {p}')
    # p = p + 1

      # while(dut.vblank.value.integer == 0):
        # await RisingEdge(dut.clk)
        # assert dut.rd_addr_valid.value.integer == 1, "RD ADDR IS NOT VALID"
        # dut.rd_data.value = pixels[dut.rd_addr.value.integer]
        # if dut.palette_addr_valid.value.integer:
        #   dut.palette_data.value = palette[dut.pallette_addr.value.integer]
        # print(f'{palette[i*3:i*3+3].hex()} {pixels[i]} {i}')
        # dut.palette_data.value =

# # Function: in_reset
# # Coroutine that is identified as a test routine. This routine tests if device stays
# # in unready state when in reset.
# #
# # Parameters:
# #   dut - Device under test passed from cocotb.
# @cocotb.test()
# async def in_reset(dut):
# 
#     start_clock(dut)
# 
#     dut.rstn.value = 0
# 
#     await Timer(1000, units="ns")
# 
#     assert dut.vblank.value.integer == 0, "vblank is 1!"
#     assert dut.hblank.value.integer == 0, "hblank is 1!"
# 
# # Function: no_clock
# # Coroutine that is identified as a test routine. This routine tests if no ready when clock is lost
# # and device is left in reset.
# #
# # Parameters:
# #   dut - Device under test passed from cocotb.
# @cocotb.test()
# async def no_clock(dut):
# 
#     dut.rstn.value = 0
# 
#     await Timer(1000, units="ns")
# 
#     assert dut.vblank.value.integer == 0, "vblank is 1!"
#     assert dut.hblank.value.integer == 0, "hblank is 1!"
