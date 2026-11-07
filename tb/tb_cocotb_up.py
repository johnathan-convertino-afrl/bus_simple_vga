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
from cocotb.triggers import FallingEdge, RisingEdge, Timer, Event
from cocotb.binary import BinaryValue
from cocotbext.up.ad import upMaster
from cocotbext.axi import AxiReadBus, AxiRamRead
import numpy as np
from PIL import GimpPaletteFile
from cocotbext.vga import VGACapture, VGATiming, VGASignals, Frame

VGA_640x480_60_25Mhz = VGATiming(
    name="640x480@60",
    h_active=640, h_front=16, h_sync=96, h_back=48,
    v_active=480, v_front=10, v_sync=2, v_back=33,
    hsync_active=0, vsync_active=0,
    pixel_clock_hz=25_000_000,
)

VGA_640x400_70_25Mhz = VGATiming(
    name="640x400@70",
    h_active=640, h_front=16, h_sync=96, h_back=48,
    v_active=400, v_front=10, v_sync=2, v_back=33,
    hsync_active=0, vsync_active=0,
    pixel_clock_hz=25_000_000,
)

GEN_IMAGE = None

GEN_PIXELS = None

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
  #uP
  cocotb.start_soon(Clock(dut.clk, 20, units="ns").start())
  #vga
  cocotb.start_soon(Clock(dut.vga_clk_25mhz, 40, units="ns").start())
  #axi dma
  cocotb.start_soon(Clock(dut.s_axi_dma_vga_aclk, 10, units="ns").start())
  
# Function: reset_dut
# Cocotb coroutine for resets, used with await to make sure system is reset.
async def reset_dut(dut):
  dut.rstn.value = 0
  dut.s_axi_dma_vga_arstn.value = 0
  dut.vga_rstn.value = 0
  await Timer(100, units="ns")
  dut.rstn.value = 1
  dut.s_axi_dma_vga_arstn.value = 1
  dut.vga_rstn.value = 1
  
# @cocotb.coroutine
async def gen_pixel_data_8bit_320(dut):
  global GEN_IMAGE
  global GEN_PIXELS

  vline  = 0
  hpixel = 0

  palette = None
  with open("VGA_Palette.gpl", "rb") as fp:
    palette = bytearray(GimpPaletteFile.GimpPaletteFile(fp).getpalette()[0])
    # no idea the 1st 3 byte element looks to be the last one, so move it.
    # for i in range(0, 3):
    #   temp = palette.pop(0)
    #   palette.append(temp)

  GEN_PIXELS = list(range(0, 256))

  GEN_PIXELS = GEN_PIXELS * 250

  GEN_PIXELS = bytearray(GEN_PIXELS)

  # temp = np.array([640, 400, 3])
  temp = np.zeros((400, 640, 3), np.uint8)
  #
  for i, p in enumerate(GEN_PIXELS):
    if(i%320 == 0 and i != 0):
      hpixel = 0
      vline  = vline + 1

    temp[vline*2][hpixel*2]  = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)
    temp[vline*2][hpixel*2+1] = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)

    temp[vline*2+1][hpixel*2]  = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)
    temp[vline*2+1][hpixel*2+1] = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)

    hpixel = hpixel + 1

  # print(f'WIDTH: {temp.shape[1]} HEIGHT: {temp.shape[0]}')

  GEN_IMAGE = Frame(temp, index=0)

# @cocotb.coroutine
async def gen_pixel_data_16bit_320(dut):
  global GEN_IMAGE
  global GEN_PIXELS

  vline  = 0
  hpixel = 0
  
  hpixel_tcount = 0
  vline_tcount = 0

  GEN_PIXELS = []
  
  GEN_PIXELS = list(range(0, 65536))
  
  temp = np.zeros((400, 640, 3), np.uint8)

  for i in range(0, 64000, 1):
    
    if(hpixel == 320):
      hpixel = 0
      vline  = vline + 1

    temp[vline*2][hpixel*2]  = np.array([(GEN_PIXELS[i] >> 8) & 0xF8, (GEN_PIXELS[i] >> 3) & 0xFC, (GEN_PIXELS[i] << 3) & 0xF8], dtype=np.uint8)
    temp[vline*2][hpixel*2+1] = np.array([(GEN_PIXELS[i] >> 8) & 0xF8, (GEN_PIXELS[i] >> 3) & 0xFC, (GEN_PIXELS[i] << 3) & 0xF8], dtype=np.uint8)

    temp[vline*2+1][hpixel*2]  = np.array([(GEN_PIXELS[i] >> 8) & 0xF8, (GEN_PIXELS[i] >> 3) & 0xFC, (GEN_PIXELS[i] << 3) & 0xF8], dtype=np.uint8)
    temp[vline*2+1][hpixel*2+1] = np.array([(GEN_PIXELS[i] >> 8) & 0xF8, (GEN_PIXELS[i] >> 3) & 0xFC, (GEN_PIXELS[i] << 3) & 0xF8], dtype=np.uint8)

    hpixel = hpixel + 1
    
  GEN_IMAGE = Frame(temp, index=0)

  #convert to byte array
  
  temp = bytearray()
  
  for i in GEN_PIXELS:
    temp.extend(bytearray(i.to_bytes(2, byteorder='little')))
    
  GEN_PIXELS = temp


# @cocotb.coroutine
async def gen_pixel_data_16bit_640(dut):
  global GEN_IMAGE
  global GEN_PIXELS

  vline  = 0
  hpixel = 0
  
  hpixel_tcount = 0
  vline_tcount = 0

  GEN_PIXELS = []
  
  GEN_PIXELS = list(range(0, 65536))
  
  GEN_PIXELS = GEN_PIXELS * 10
  
  temp = np.zeros((480, 640, 3), np.uint8)

  for i in range(0, 307200, 1):
    
    if(hpixel == 640):
      hpixel = 0
      vline  = vline + 1

    temp[vline][hpixel]  = np.array([(GEN_PIXELS[i] >> 8) & 0xF8, (GEN_PIXELS[i] >> 3) & 0xFC, (GEN_PIXELS[i] << 3) & 0xF8], dtype=np.uint8)

    hpixel = hpixel + 1
    
  GEN_IMAGE = Frame(temp, index=0)
  
  #convert to byte array
  
  temp = bytearray()
  
  for i in GEN_PIXELS:
    temp.extend(bytearray(i.to_bytes(2, byteorder='little')))
    
  GEN_PIXELS = temp

# @cocotb.coroutine
async def gen_pixel_data_8bit_640(dut):
  global GEN_IMAGE
  global GEN_PIXELS

  vline  = 0
  hpixel = 0

  palette = None
  with open("VGA_Palette.gpl", "rb") as fp:
    palette = bytearray(GimpPaletteFile.GimpPaletteFile(fp).getpalette()[0])
    # no idea the 1st 3 byte element looks to be the last one, so move it.
    # for i in range(0, 3):
    #   temp = palette.pop(0)
    #   palette.append(temp)

  GEN_PIXELS = list(range(0, 256))

  GEN_PIXELS = GEN_PIXELS * 1200

  GEN_PIXELS = bytearray(GEN_PIXELS)

  temp = np.zeros((480, 640, 3), np.uint8)
  #
  for i, p in enumerate(GEN_PIXELS):
    if(i%640 == 0 and i != 0):
      hpixel = 0
      vline  = vline + 1

    temp[vline][hpixel]  = np.array([palette[p*3] & 0xFC, palette[p*3+1] & 0xFC, palette[p*3+2] & 0xFC], dtype=np.uint8)

    hpixel = hpixel + 1

  # print(f'WIDTH: {temp.shape[1]} HEIGHT: {temp.shape[0]}')

  GEN_IMAGE = Frame(temp, index=0)

# @cocotb.coroutine
async def gen_pixel_data_disabled(dut):
  global GEN_IMAGE

  temp = np.zeros((480, 640, 3), np.uint8)

  GEN_IMAGE = Frame(temp, index=0)

# Function: test_16bit_640_default
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_16bit_640_default(dut):

    start_clock(dut)

    await reset_dut(dut)

    up_master = upMaster(dut, "up", dut.clk, dut.rstn)
    
    await gen_pixel_data_16bit_640(dut)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "s_axi_dma_vga"), dut.s_axi_dma_vga_aclk, dut.s_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    axi_ram.write(0x0000, GEN_PIXELS)
    
    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)
    
    vga_cap = VGACapture(dut.vga_clk_25mhz, SIMPLE_VGA_SIG, VGA_640x480_60_25Mhz, out_dir="frame_cap", name="640x480_16bit")
    
    vga_cap.start()
    
    frames = await vga_cap.wait_for_frames(1)
    
    vga_cap.save_gif()
    
    frames[0].assert_matches(GEN_IMAGE, tolerance = 0)
    
# Function: test_8bit_640_default
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_8bit_640_default(dut):

    start_clock(dut)

    await reset_dut(dut)

    up_master = upMaster(dut, "up", dut.clk, dut.rstn)
    
    await gen_pixel_data_8bit_640(dut)
    
    await up_master.write(3, 0x00000008)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "s_axi_dma_vga"), dut.s_axi_dma_vga_aclk, dut.s_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    axi_ram.write(0x0000, GEN_PIXELS)
    
    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)
    
    vga_cap = VGACapture(dut.vga_clk_25mhz, SIMPLE_VGA_SIG, VGA_640x480_60_25Mhz, out_dir="frame_cap", name="640x480_8bit")
    
    vga_cap.start()
    
    frames = await vga_cap.wait_for_frames(1)
    
    vga_cap.save_gif()
    
    frames[0].assert_matches(GEN_IMAGE, tolerance = 0)
    
# Function: test_16bit_320_default
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_16bit_320_default(dut):

    start_clock(dut)

    await reset_dut(dut)

    up_master = upMaster(dut, "up", dut.clk, dut.rstn)
    
    await gen_pixel_data_16bit_320(dut)
    
    await up_master.write(3, 0x00000010)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "s_axi_dma_vga"), dut.s_axi_dma_vga_aclk, dut.s_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    axi_ram.write(0x0000, GEN_PIXELS)
    
    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)
    
    vga_cap = VGACapture(dut.vga_clk_25mhz, SIMPLE_VGA_SIG, VGA_640x400_70_25Mhz, out_dir="frame_cap", name="320x200_16bit")
    
    vga_cap.start()
    
    frames = await vga_cap.wait_for_frames(1)
    
    vga_cap.save_gif()
    
    frames[0].assert_matches(GEN_IMAGE, tolerance = 0)
    
# Function: test_8bit_320_default
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_8bit_320_default(dut):

    start_clock(dut)

    await reset_dut(dut)

    up_master = upMaster(dut, "up", dut.clk, dut.rstn)
    
    await gen_pixel_data_8bit_320(dut)
    
    await up_master.write(3, 0x00000018)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "s_axi_dma_vga"), dut.s_axi_dma_vga_aclk, dut.s_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    axi_ram.write(0x0000, GEN_PIXELS)
    
    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)
    
    vga_cap = VGACapture(dut.vga_clk_25mhz, SIMPLE_VGA_SIG, VGA_640x400_70_25Mhz, out_dir="frame_cap", name="320x200_8bit")
    
    vga_cap.start()
    
    frames = await vga_cap.wait_for_frames(1)
    
    vga_cap.save_gif()
    
    frames[0].assert_matches(GEN_IMAGE, tolerance = 0)

# Function: test_blank
# Coroutine that is identified as a test routine.
# ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def test_blank(dut):

    start_clock(dut)

    await reset_dut(dut)

    up_master = upMaster(dut, "up", dut.clk, dut.rstn)
    
    await gen_pixel_data_disabled(dut)
    
    await up_master.write(3, 0x00000020)
    
    axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "s_axi_dma_vga"), dut.s_axi_dma_vga_aclk, dut.s_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
    
    SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)
    
    vga_cap = VGACapture(dut.vga_clk_25mhz, SIMPLE_VGA_SIG, VGA_640x480_60_25Mhz, out_dir="frame_cap", name="blank")
    
    vga_cap.start()
    
    frames = await vga_cap.wait_for_frames(1)
    
    vga_cap.save_gif()
    
    frames[0].assert_matches(GEN_IMAGE, tolerance = 0)
    
# 
# # Function: increment_test_read
# # Coroutine that is identified as a test routine. Setup up read gpio
# # ADDRESS MAP FOR uP: 0=0,4=1,8=2,C=3
# #
# # Parameters:
# #   dut - Device under test passed from cocotb.
# @cocotb.test()
# async def increment_test_read(dut):
# 
#     start_clock(dut)
# 
#     await reset_dut(dut)
# 
#     up_master = upMaster(dut, "up", dut.clk, dut.rstn)
# 
#     await up_master.write(1, ~0)
#     
#     axi_ram = AxiRamRead(AxiReadBus.from_prefix(dut, "s_axi_dma_vga"), dut.s_axi_dma_vga_aclk, dut.s_axi_dma_vga_arstn, reset_active_level=False, size=2**32)
#     
#     SIMPLE_VGA_SIG = VGASignals(hsync = dut.vga_hsync, vsync = dut.vga_vsync, red = dut.vga_r, green = dut.vga_g, blue = dut.vga_b, red_width = 6, green_width = 6, blue_width = 6)
#     
#     axi_ram.write(0x0000, b'beef')
#     data = axi_ram.read(0x0000, 4)
#     axi_ram.hexdump(0x0000, 4, prefix="RAM")
#     
#     # start_gen_pixel_data_16bit_640(dut)
#     # 
#     # vga_cap = VGACapture(dut.clk, SIMPLE_VGA_SIG, VGA_640x480_60_25Mhz, out_dir="frame_cap", name="640x480_16bit")
#     # 
#     # vga_cap.start()
#     # 
#     # frames = await vga_cap.wait_for_frames(1)
#     # 
#     # vga_cap.save_gif()
#     # 
#     # frames[0].assert_matches(GEN_IMAGE, tolerance = 0)
# 
#     # for x in range(0, 2**8):
#     # 
#     #     dut.gpio_io_i.value = x
#     # 
#     #     data = await up_master.read(0)
#     # 
#     #     tri  = dut.gpio_io_t.value.integer
#     # 
#     #     assert data == x, "SENT DATA OVER DOES NOT MATCH GPIO DATA"
#     #     assert tri  == 0xFFFFFFFF, "TRISTATE IS NOT ALL 1's FOR INPUT"

# Function: in_reset
# Coroutine that is identified as a test routine. This routine tests if device stays
# in unready state when in reset.
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def in_reset(dut):

    start_clock(dut)

    dut.rstn.value = 0

    await Timer(100, units="ns")

    assert dut.up_wack.value.integer == 0, "uP WACK is 1!"
    assert dut.up_rack.value.integer == 0, "uP RACK is 1!"

# Function: no_clock
# Coroutine that is identified as a test routine. This routine tests if no ready when clock is lost
# and device is left in reset.
#
# Parameters:
#   dut - Device under test passed from cocotb.
@cocotb.test()
async def no_clock(dut):

    dut.rstn.value = 0

    await Timer(100, units="ns")

    assert dut.up_wack.value.integer == 0, "uP WACK is 1!"
    assert dut.up_rack.value.integer == 0, "uP RACK is 1!"
